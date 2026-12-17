# Area B: C memory and lifetime operations on non-trivial C++ types

Repo: `/home/vimkim/gh/cb/develop` at HEAD `ee957d8b63` (develop). The repo was only read. Every compiler and analyzer run used `-fsyntax-only` or clang-tidy, and all output went to `/home/vimkim/.local/state/c-as-cpp-survey/evidence/B/`.
Toolchain: g++ 11.5 (`-std=c++17`), Homebrew clang/clang-tidy/libclang 23.1.5.

## 1. Bottom line

* **No Critical or High defect was found in this area.** Every non-trivial type that is allocated with the malloc family is one of three cases:
  * it is constructed correctly with `placement_new` and destroyed with an explicit destructor call (17 types);
  * it repeats its constructor by hand, so it works by accident (about 10 types);
  * it is trivially copyable and only has a non-trivial default constructor, so it is harmless in practice (E class).
* **The compiler guard for this bug class is effectively off, and that is a systemic finding.** The full debug build and our 1533-TU sweep both report **0** `-Wclass-memaccess`. The reason is not that the code is clean. Three mechanisms hide the warning:
  1. 20 destination arguments of `memset`/`memcpy` are cast explicitly to `(void *)`. Removing the cast brings the warning back at 5 of the 5 sites tested.
  2. In SERVER_MODE, `memory_cwrapper.h` redefines `malloc`/`calloc`/`realloc`/`free` as `cub_*` wrappers. GCC checks only the builtin `realloc`, so a `realloc` of a non-trivial type is never diagnosed.
  3. `#pragma GCC diagnostic ignored "-Winvalid-offsetof"` suppresses the offsetof warning in `scan_manager.h`.
* **Shared memory and qsort are clean.**
  * The broker shared-memory types are all trivial (verified).
  * There are 0 qsort calls on non-trivially-copyable element types (45 qsort sites checked).
  * There are 0 bit copies of polymorphic objects.

## 2. Quantitative summary

### 2.1 Compiler and analyzer sweeps (every C++ compile entry: 1533 entries, 576 unique files)

| Tool / flag | Raw | Unique locations | Note |
|---|---|---|---|
| g++ `-Wclass-memaccess` | 0 | 0 | Hidden by casts and wrappers (see B-1) |
| g++ `-Winvalid-offsetof` | 0 | 0 | 2 pragma-suppressed blocks, `scan_manager.h:534,549` |
| g++ `-Wconditionally-supported` | 31 | 14 | All are function-pointer to object-pointer casts (dlsym style); not area B. Handed to the other teams. |
| clang `-Wnontrivial-memcall`, `-Wdynamic-class-memaccess`, `-Wnontrivial-memaccess`, `-Wnon-pod-varargs`, `-Winvalid-offsetof`, `-Wsizeof-pointer-memaccess` | 0 | 0 | Also silenced by `(void*)` casts (clang suggests exactly that cast) |
| clang-tidy `bugprone-undefined-memory-manipulation`, `cert-oop57-cpp` | 0 | 0 | 574 TUs; 1 timeout (`src/parser/xasl_generation.c`) |
| clang-tidy `clang-analyzer-unix.MismatchedDeallocator` | 28 | 28 | All 28 are false positives caused by `#define new` (B-10) |
| clang-tidy `bugprone-suspicious-memory-comparison` | 2 | 2 | `expr_compile.c:2466,2468` memcmp of float/double (NaN and -0.0 semantics). Outside area B. |
| `build_preset_debug_gcc/build.log` (a full 1698-step build) | 0 class-memaccess | | Only 12 `-Wmaybe-uninitialized` and 2 bison conflicts |

### 2.2 AST census with libclang plus exact GCC type traits

Method: for each unique TU (preferring the server `cubrid` entry, then `cs`, then `sa`), every allocator call cast to `T*` and every pointer argument of a mem/free-family call was resolved past all casts to its record type. The traits of the 810 distinct record types were then computed with g++ builtins (`__is_trivially_copyable`, `__has_trivial_destructor`, `__is_trivially_constructible`, `__is_trivially_assignable(T&, const T&)`, `__is_polymorphic`, `__is_standard_layout`).

Note: clang's `__is_trivially_copyable` reports a struct with a `std::atomic` member as trivially copyable, and so does GCC 11. The classification therefore uses the copy-assign/copy-ctor triviality, which is what `-Wclass-memaccess` checks.

* Raw record-typed rows: 5309. Distinct record types: 810.
* Hits on non-trivial types, deduplicated by (location, argument): **191**, covering **41 types**.
* Malloc-family allocation sites of non-trivial types: **63 sites, 34 types**.
  * By class: A polymorphic 2, B non-trivial destructor 16, D deleted or non-trivial copy-assign (std::atomic or mutex style) 12, E non-trivial default constructor only 4.
* mem* sites (memset/memcpy/memmove/memcmp/qsort) on non-trivial types: 27 unique locations. **20 destination sites carry an explicit `(void *)` cast** that hides the warning.
* free/realloc-family sites on non-trivial types: 88.
* Allocation sites with no construction within 40 lines (heuristic, then triaged by hand): 17 types, 27 sites (`B/pairing.txt`).

Per module (`kind:class`, from `B/counts.txt`):

| Module | Hits |
|---|---|
| base | memfn:D 2, alloc:B 1, free:B 2, alloc:D 6, free:D 7 |
| connection | alloc:D 2, free:D 3 |
| executables (unit tests) | memfn:B 1, alloc:B 1, free:B 2 |
| parser | memfn:E 8, alloc:E 3, free:E 15 |
| query | alloc:A 2, free:A 3, alloc:B 6, free:B 17, alloc:D 3, free:D 3, memfn:D 3, alloc:E 3, memfn:E 9, free:E 7 |
| query/parallel | alloc:B 15, free:B 1 |
| session | alloc:B 1 |
| storage | alloc:B 3, free:B 2, alloc:D 9, free:D 19, alloc:E 2 |
| transaction | alloc:B 3, free:B 3, memfn:B 1, alloc:D 2, free:D 3, memfn:D 15, alloc:E 1, memfn:E 1, free:E 1 |

Textual count: `grep -rnE "mem(set|cpy|move) *\(\s*\(void *\*\)" src` finds 102 sites. By module: connection 26, executables 22, query 18, transaction 15, base 8, broker 7, sp 4, storage 1, optimizer 1. Most of them cast trivially-copyable types; the AST pass isolates the 20 that hide a real non-trivial type.

## 3. Findings

### B-1 — Medium — Verified — `-Wclass-memaccess` is blinded across the codebase (casts, malloc macros, pragma)

Evidence:

* **Casts.** The 20 destination sites are in `B/nontrivial_hits.json` (filter `explicit_cast=true`, `arg=0`). Examples:
  * `src/transaction/lock_manager.c:1463` `memset ((void *) tran_lock, 0, SIZEOF_LK_TRAN_LOCK);`. `LK_TRAN_LOCK` embeds `lock_group group;` (`lock_manager.c:550`), which holds `pthread_mutex_t`, `pthread_cond_t` and 3 `std::atomic` (`src/transaction/lock_group.hpp:158-168`).
  * `src/base/object_representation_sr.c:2356` `memset ((void *) rep->indexes, 0, ...)`. `OR_INDEX` has `mutable std::atomic<UINT64> repl_key_digest;` (`object_representation_sr.h:212`).
  * `src/query/query_executor.c:8033-8035, 8717, 8791, 8796`.
  * `src/transaction/log_page_buffer.c:1569,1631,1692,1775`, `log_manager.c:9871,9898` and `log_applier.c:10169` (`LOG_HEADER`).
  * `src/executables/unittests_snapshot.c:235`. Its comment at lines 231-234 says the cast exists to suppress the warning: "Using memset() on LOG_TDES is not appropriate... we ensure that no compile warnings are triggered."
* **Unmask experiment.** We copied the TU to the scratch area, removed only the `(void *)` and compiled it with the same flags (`B/unmask/unmask.log`). 5/5 memset/memcpy sites warn. For example:

  ```
  lock_manager_unmask.c:1463:10: warning: 'void* memset(void*, int, size_t)' clearing an object of type 'LK_TRAN_LOCK' ... with no trivial copy-assignment [-Wclass-memaccess]
  query_executor_unmask.c:8033:10: warning: ... clearing an object of non-trivial type 'struct regu_variable_list_node' ...
  log_page_buffer_unmask.c:1775:10: warning: 'void* memcpy(...)' writing to an object of type 'LOG_HEADER' ... with no trivial copy-assignment
  ```
* **Malloc macros.** `src/base/memory_cwrapper.h:201-205` (SERVER_MODE) has `#define realloc(ptr, sz) cub_realloc(ptr, sz, __FILE__, __LINE__)`, and the same for `malloc`, `calloc` and `free`. GCC's check covers only the builtin realloc. The demo `B/unmask/realloc_wrapper_demo.cpp` shows that `realloc(S*)` warns ("moving an object of non-trivially copyable type") and the wrapper call does not. So `lock_manager.c:1506` (B-2) is invisible to the compiler.
* **Pragma.** `src/query/scan_manager.h:534-535, 548-550` push `-Winvalid-offsetof` off (see B-9).
* Two places already rewrote such sites after the warning fired, which shows the warning is live and wanted:
  * `page_buffer.c:935-937`: "PGBUF_BCB embeds a std::atomic member, so a raw memset trips -Wclass-memaccess; value-initialize via placement new".
  * `log_page_buffer.c:1393`: "Use placement new instead of memset to avoid -Wclass-memaccess".

Impact: the only automatic guard against memset, memcpy or realloc on a struct that later gains a `std::string`, `std::vector` or mutex member is turned off at exactly the sites where it matters. Today's hits are benign (see B-2 to B-8), but a member added to `LK_TRAN_LOCK`, `OR_INDEX` or `LOG_HEADER` would go undiagnosed.

Fix:
* Ban bare `(void *)` casts on mem* destinations.
* Add a checked helper such as `template<class T> void cub_memzero(T*, size_t n)` with `static_assert(std::is_trivially_copyable_v<T> || cub_allow_memzero<T>::value)`, so each exception is named in one place.
* Mark the `cub_*` wrappers with `__attribute__((alloc_size))` and add an `-Wclass-memaccess`-equivalent `static_assert` in a typed `cub_realloc<T>`.
* Optionally add a CI job that runs the libclang census (`B/ast_scan.py` + `B/traits.py` + `B/classify.py`) and diffs the result.

### B-2 — Low on Linux (would be High on a platform with self-referential mutexes) — Verified — `realloc` moves live `lock_group` objects

Evidence:
* `src/transaction/lock_manager.c:1506`: `new_table = (LK_TRAN_LOCK *) realloc (lk_Gl.tran_lock_table, SIZEOF_LK_TRAN_LOCK * total_indices);`
* Each existing slot holds a `lock_group` built with `placement_new (&tran_lock->group, tran_index);` (`lock_manager.c:1467`) and destroyed with `(&tran_lock->group)->~lock_group ();` (`lock_manager.c:7270`).
* `lock_group` has `explicit lock_group(int)`, `~lock_group()`, deleted copy, `std::atomic<int> m_sections`, `pthread_mutex_t m_mutex`, `pthread_cond_t m_cond` and `std::atomic<THREAD_ENTRY*> m_owner/m_guest` (`lock_group.hpp:77-80, 158-168`).
* The comment at `lock_manager.c:1478-1497` (line 1490) admits the problem: "Moving an initialized mutex is not portable - the Windows pthread_mutex_t carries a pointer to itself", and argues safety only by quiescence.

Impact: realloc bit-moves non-trivially-relocatable C++ objects. That is UB, but it works by accident because glibc NPTL mutex/cond and libstdc++ `std::atomic` hold no self-pointers. There is no destructor or constructor pairing for the moved-from objects (acceptable only because realloc frees the source).

Fix: allocate a new table, `placement_new` each new slot, move-construct the old slots (or keep an array of pointers to individually allocated slots), then destroy the old ones. Or keep a fixed-capacity table sized at boot.

### B-3 — Low — Verified — Lock-free hash entry types have two construction paths; the hidden fallback mallocs them without their constructors

Evidence (type definition → old-path `f_alloc`):

| Type | Constructor / destructor | `f_alloc` (malloc, no constructor) |
|---|---|---|
| `dwb_slots_hash_entry` | `src/storage/double_write_buffer.cpp:246-254` | `double_write_buffer.cpp:1273` (manual `pthread_mutex_init`) |
| `fpcache_ent` | `src/query/filter_pred_cache.c:247-255` | `filter_pred_cache.c:266` |
| `lk_res` | `src/transaction/lock_manager.c:1038-1046` | `lock_manager.c:1052`; `free` at 1067 without destructor |
| `session_state` | `src/session/session.c:265-279` | `session.c:291` |
| `spage_save_head` | `src/storage/slotted_page.c:262-270` | `slotted_page.c:283` |
| `xasl_cache_ent` | `src/query/xasl_cache.c:597-613` | `xasl_cache.c:634` |

* Path selection is in `src/thread/thread_lockfree_hash_map.hpp:132-140`: `if (prm_get_bool_value (PRM_ID_ENABLE_NEW_LFHASH)) init_as_new(...) else init_as_old(...)`.
* The new path constructs: `src/base/lockfree_freelist.hpp:207` `node = new (std::nothrow) free_node ();`.
* The old path calls `edesc->f_alloc ()` (`src/base/lock_free.c:640`).
* `new_lfhash` is a hidden parameter, default `true` (`system_parameter.c:4623-4628`).
* Correct counter-example in the same codebase: `src/query/serial.c:3466-3471` does `return placement_new (entry);`, and `serial.c:3481` calls `->~serial_entry ()`.
* Drift evidence: `xcache_entry_alloc` sets `list_ht_no = -1` (`xasl_cache.c:644`), but the constructor (`xasl_cache.c:597-603`) does not.

Impact: these types have a user-provided destructor, so they are not implicit-lifetime, and using malloc'd storage as an object is formally UB. In practice the constructors only call `pthread_mutex_init` or zero pointers, so the mirrored hand init makes it work. It becomes a real bug the day someone adds a `std::` member to the constructor of one of these types: the fallback path would then use an unconstructed object.

Fix: make every `f_alloc`/`f_free` pair `placement_new`/`~T()` as serial.c does, or delete the old lf_hash path.

### B-4 — Low (latent invariant violation) — Verified — `or_attribute`'s constructor is bypassed by `calloc` in 5 places

Evidence:
* The constructor at `src/base/object_representation_sr.h:135-140` does `memset (this, 0x00, offsetof (OR_ATTRIBUTE, auto_increment)); auto_increment.serial_obj = oid_Null_oid; auto_increment.cached_num = -1;`. `or_auto_increment` holds 3 `std::atomic` members (`object_representation_sr.h:83-88`; `cached_num` is commented "-1 = unresolved").
* Allocations without construction: `object_representation_sr.c:2456, 2467, 2478` (current representation: attributes, shared, class), `3043` (old representation) and `3238` (all representations), all `(OR_ATTRIBUTE *) calloc (...)`.
* The invariant is re-applied by hand only for `rep->attributes` in the current representation (`object_representation_sr.c:2568-2570`).
* For shared/class attributes and old/all representations, calloc leaves `serial_obj = {0,0,0}`. `OID_ISNULL` tests `pageid == NULL_PAGEID (-1)`, so that is *not* a null OID. It also leaves `cached_num = 0` ("resolved, uncached") instead of -1.
* The consumer `heap_file.c:26099-26211` (`OID_ISNULL (&serial_obj_oid)`, `if (ai_cached_num < 0)`) reads `last_classrepr->attributes`, which always comes from `or_get_classrep (..., NULL_REPRID)` → current representation (`object_representation_sr.c:3379-3381`). So the bug is not reachable today.

Fix: `placement_new` the arrays (or `new OR_ATTRIBUTE[n]`), or initialize `auto_increment` in every allocation path.

### B-5 — Low — Verified — C structs that gained `std::atomic` members are malloc'd or memset without construction

Evidence:
* `css_conn_entry` (5 `std::atomic` at `src/connection/connection_defs.h:574-579`): `malloc` at `connection_sr.c:460`, `connection_cl.cpp:209`; `free` at `connection_cl.cpp:266` and `connection_sr.c:522,569`. Initialized by `css_initialize_conn`.
* `OR_INDEX`: `object_representation_sr.c:2349-2356` (malloc + `(void*)` memset). Its comment "all zero is also the 'not computed' value of repl_key_digest, a lock-free atomic word" relies on the object representation of `std::atomic`.
* `DISK_CACHE` (`std::atomic<DISK_STAB_SNAPSHOT *> stab_snapshots[]`, `disk_manager.c:219`): malloc at `disk_manager.c:2761`, field-wise init.
* `PGBUF_BCB`: `page_buffer.c:6287` malloc, then member-only `placement_new (&bufptr->atomic_latch, 0)` at 6325.
* `LOG_ZIP` (NSDMI, deleted copy, `log_compress.h:54-67`): malloc at `log_compress.c:313`, NSDMI values repeated by hand at 318-320.
* `QEXEC_GBY_PX` and `QFILE_LIST_SECTOR_SCAN_INFO`: memset, then `placement_new` (`query_executor.c:8714-8718, 8766-8797`). This one is correct.

Impact:
* Works by accident: in libstdc++ C++17, `std::atomic<integral|pointer>` is trivially default-constructible and trivially destructible, and lock-free.
* Forward risk (Suspected): under C++20, `std::atomic`'s default constructor value-initializes, so it is no longer trivial. Its copy and move constructors are deleted, so it has no trivial eligible constructor and stops being an implicit-lifetime type. Malloc-without-construction of these structs then becomes formally UB, and it will warn if the casts are removed.

Fix: placement-new the struct (or a `std::atomic` member wrapper) right after allocation; drop memset on atomics.

### B-6 — Low — Verified (design) / Suspected (concurrency) — `LOG_HEADER` is memcpy'd although it has a deleted assignment and atomic LSAs

Evidence:
* `LOG_LSA_ATOMIC append_lsa`, `eof_lsa` (`src/transaction/log_storage.hpp:139,161`).
* `log_lsa_atomic` deletes `operator=` and is pinned with `static_assert (std::is_trivially_copyable<log_lsa_atomic>::value ...)` (`log_lsa.hpp:77-96`). It is trivially copyable on purpose so that the header keeps its disk image.
* memcpy sites: `log_page_buffer.c:1569,1631,1692,1775`, `log_manager.c:971,9871,9898`, `log_applier.c:10169`, `log_writer.c:2463`.
* `log_lsa.hpp:68-72` says the field is "advanced under its own lock while other threads read it without that lock".
* `log_manager.c:9871` copies `log_Gl.hdr` under `LOG_CS_ENTER_READ_MODE`. The writers (`log_page_buffer.c:2741,3110,3555,4459,4686`, `log_append.cpp:153`) are in flush/append paths.

Impact: the memcpy is the intended way to copy this type (fine). If any writer stores `hdr.append_lsa`/`eof_lsa` without holding LOG_CS in write mode, the bulk memcpy is a non-atomic read racing an atomic store, and could tear an LSA in a copied or flushed header. **Handed to the concurrency team; not proven.**

### B-7 — Low (test code only) — Verified — The unit test memsets a never-constructed `LOG_TDES` and frees constructed `THREAD_ENTRY` without destructors

Evidence:
* `src/executables/unittests_snapshot.c:296-304` carves `LOG_TDES` out of a malloc'd area: `area->tdesarea = ((LOG_TDES *) ((char *) area + sizeof (LOG_ADDR_TDESAREA)));`.
* Line 235 then does `memset ((void *) tdes, 0, sizeof (LOG_TDES));`. `log_tdes` has a non-trivial destructor and copy (traits: TC=0, TD=0).
* `THREAD_ENTRY` is created with `new ((*thread_array) + i) THREAD_ENTRY ();` (line 277) but freed with `free_and_init (*thread_array)` at 327 and 368 without `~entry()`. That leaks the entry's `std::` members.
* Production is correct: `log_tran_table.c:237` `new LOG_TDES[num_indices]` with `delete []` at 346-391.

Fix: use `new LOG_TDES[n]` / `delete[]`, and call `~THREAD_ENTRY()` before free.

### B-8 — Low — Verified — `AREA_BLOCK` embeds a `lockfree::bitmap` that is never constructed or destroyed

Evidence:
* `src/base/area_alloc.h:51-55` declares `LF_BITMAP bitmap;`. `lockfree::bitmap` has a user constructor and destructor and 3 `std::atomic` members (`src/base/lockfree_bitmap.hpp:43-44, 56-71`; the constructor at `lockfree_bitmap.cpp:37-45` initializes the fields).
* `area_alloc.c:302` mallocs, and line 314 calls `new_block->bitmap.init (...)` instead of constructing.
* Frees at `area_alloc.c:441, 615` call `bitmap.destroy ()` and then `free_and_init (block)`, with no `~bitmap()` (the destructor would call `destroy()` a second time).

Impact: works by accident because `init()` and `destroy()` mirror the constructor and destructor. Formally UB.

Fix: `placement_new (&new_block->bitmap)` and `new_block->bitmap.~bitmap()`.

### B-9 — Low — Verified — Union punning across non-standard-layout scan IDs, with `-Winvalid-offsetof` suppressed

Evidence:
* `src/query/scan_manager.h:706-714` declares a union of `HEAP_SCAN_ID hsid`, `PARALLEL_HEAP_SCAN_ID phsid`, `PARALLEL_INDEX_SCAN_ID pisid` and `INDX_SCAN_ID isid`.
* The "mirror" layout is pinned by `static_assert (offsetof (HEAP_SCAN_ID, batch_spec) == offsetof (PARALLEL_HEAP_SCAN_ID, batch_spec) ...)` under `#pragma GCC diagnostic ignored "-Winvalid-offsetof"` (`scan_manager.h:532-563`).
* The types are not standard-layout because `heap_scancache` mixes `public:`/`private:` (`src/storage/heap_file.h:161,195`). Traits: `heap_scancache` SL=0, `scan_id_struct` SL=0.

Impact: the C++ common-initial-sequence guarantee covers only standard-layout structs. Reading one union member's fields through another relies on GCC/Clang layout. The static_asserts catch layout drift, but not optimizer aliasing assumptions.

Fix: make the shared prefix a standard-layout sub-struct that both IDs embed as their first member, or drop the punning.

### B-10 — Info — Verified — All 28 `MismatchedDeallocator` reports are artifacts of the server's `#define new`

Evidence:
* `src/base/memory_wrapper.hpp:68-81`, under SERVER_MODE without ASan: `inline void *operator new (size_t size, const char *file, const int line) noexcept { return cub_alloc (size, file, line); }`, plus `#define new new(__FILE__, __LINE__)`.
* The global `operator delete` is replaced in `src/base/memory_wrapper.cpp:33-35, 92-101` and frees via `cub_free`.
* In every report the "Memory is allocated" note points at `memory_cwrapper.h:101` or `:109` (the `malloc` inside `cub_alloc`). For example, `log_tran_table.c:356` `delete [] area->tdesarea` where line 237 is `new LOG_TDES[num_indices]`.

Related hazards:
* This macro forces the rule "memory_wrapper.hpp must be included last" (`memory_wrapper.hpp:37-45`).
* It breaks the `new (p) T` syntax, which is why the `placement_new()` helper exists (`memory_wrapper.hpp:27-31`).
* In CS/SA builds `new` and `malloc` are *not* unified, so a mismatch there would be real. This sweep analyzed server TUs where both builds exist; CS/SA-only regions were not analyzed by clang-tidy.

### Negative results (verified clean)

* **Polymorphic objects:** the hash-join tasks `hjoin_exch_worker_task`, `hjoin_p2_worker_task` and `hjoin_ht0_build_task` are malloc'd and then `placement_new`'d (`query_hash_join.c:3941, 9285/9306, 11530/11547`), and destroyed with `this->~T(); free(this);` (`query_hash_join.c:3899-3900, 7757-7758, 10906-10907`). This is correct.
* **Correct placement-new / explicit-destructor pairs:**
  * `parallel_scan::accumulative_trace_storage` (14 allocations in `px_scan.cpp`; destructors in `query_executor.c:2415,2495,2555` and `query_dump.c`)
  * `memoize::storage`, `memoize::value` (`memoize.cpp:556/562, 992/999, 1116, 617`)
  * `parallel_query::worker_manager` (`px_worker_manager.cpp:66/73, 103`)
  * `std::vector<ftab_set>` (`btree_sort.c:2103/2110, 1400`)
  * `serial_entry`, `sort_px_list_state`, `qexec_gby_px`, `qfile_list_sector_scan_info`, `disk_stab_snapshot` + `std::atomic<DISK_STAB_UNIT>[]` (member-wise `placement_new`, `disk_manager.c:2958, 2976`), `pgbuf_copy_buffer` (`page_buffer.c:937`)
  * `upddel_class_info_internal` (member-level `m_unique_stats.construct()`/`destruct()`, `query_executor.c:39677, 39836`; `btree_unique.cpp:156-165`)
* **qsort:** 0 of 45 qsort sites sort a non-trivially-copyable element type.
* **Shared memory:** `T_SHM_APPL_SERVER`, `T_SHM_BROKER`, `T_SHM_PROXY`, `T_APPL_SERVER_INFO`, `T_BROKER_INFO` and `T_SHARD_CONN_INFO` all pass trivially copyable, copy-assignable, default-constructible and destructible (static_assert probe on the `broker_shm.c` TU). The `uw_shm_open`/`uw_shm_create` casts are listed by grep: 63 sites, 4 types. No server-side shm types were found (`grep shm_open|shmget|mmap` hits only broker, cm_common, util_service and the heaplayers allocator).
* **E class** (trivially copyable; only an NSDMI or user default constructor): `seman_compatible_info`, `regu_variable_list_node`, `key_val_range`, `pt_coll_infer`, `sort_px_list_state`, `log_arv_header`, `archive_log_header_scan_context`. That is 41 memops and 9 allocations. The defaults are lost under malloc, but every site re-initializes explicitly (for example `semantic_check.c:715-724`, `query_executor.c:8033-8035`). No impact.
* Struct assignment of non-trivial structs calls `operator=` in C++ and is safe by construction, so it was not counted.

## 4. Coverage limits

* One TU per source file: server preferred, then cs, then sa. Code under `#if !defined(SERVER_MODE)` inside server-preferred files was not AST-scanned.
* Allocations not cast directly from an allocator call are not detected. Examples: carving with `(T*)((char*)p + off)` (found manually, B-7) and storage kept in `void*`.
* Types whose traits could not be resolved: `__va_list_tag` (trivial, va_list copy), two unnamed unions, `cubstorage::bestspace::bitmap` (one `uint8_t` with a user constructor; trivially copyable by inspection, `bestspace.hpp:161-175`), and `bestspace_registry::registry_entry` and `ht_obj_info` (plain C members by inspection).
* `-fsyntax-only` does not run GCC middle-end diagnostics. The full build log was checked for those.

## 5. Raw artifacts (under `/home/vimkim/.local/state/c-as-cpp-survey/evidence/B/`)

* `raw_gcc.log` (concatenation of `logs_gcc/*.log`, 1533 TUs)
* `raw_clang.log` (`logs_clang/`)
* `raw_tidy.log` (`logs_tidy/`, 574 TUs)
* `ast_raw.jsonl` (5309 rows), `ast_unique.json`, `traits.json` + `traitsstruct.json`, `traits_errors.json`
* `nontrivial_hits.json` (191 rows), `hits_detail.txt`, `pairing.txt`, `counts.txt`, `classify.out`
* `unmask/unmask.log` and `unmask/*_unmask.c(pp)` (cast-removed copies), `unmask/realloc_wrapper_demo.cpp`
* Scripts: `gen.py`, `run.py`, `ast_scan.py`, `traits.py`, `classify.py`, `tidy_one.sh`

## 6. Exact commands

```bash
E=/home/vimkim/.local/state/c-as-cpp-survey/evidence/B; cd $E
# suppression search
grep -rn "class-memaccess\|Wno-class\|invalid-offsetof" --include=CMakeLists.txt --include=*.cmake --include=*.c --include=*.cpp --include=*.h --include=*.hpp /home/vimkim/gh/cb/develop
grep -rn "GCC diagnostic ignored" /home/vimkim/gh/cb/develop/src
grep -n "class-memaccess\|invalid-offsetof\|non-pod" /home/vimkim/gh/cb/develop/build_preset_debug_gcc/build.log
# GCC sweep: every g++ entry of compile_commands.json, -o/-MD/-MF/-MT/-c stripped, cwd=entry directory
python3 gen.py gcc -Wclass-memaccess -Winvalid-offsetof -Wconditionally-supported
seq 0 1532 | xargs -P 16 -n1 python3 run.py gcc          # CCACHE_DISABLE=1, -fsyntax-only
cat logs_gcc/*.log > raw_gcc.log
grep -o "\[-W[^]]*\]" raw_gcc.log | sort | uniq -c
# clang sweep
python3 gen.py clang -Wno-unknown-warning-option -Wnontrivial-memcall -Wdynamic-class-memaccess -Wnontrivial-memaccess -Wnon-pod-varargs -Winvalid-offsetof -Wsizeof-pointer-memaccess -ferror-limit=5
seq 0 1532 | xargs -P 16 -n1 python3 run.py clang; cat logs_clang/*.log > raw_clang.log
# AST census + exact g++ traits + classification
python3 ast_scan.py            # libclang 23, -resource-dir $(clang++ -print-resource-dir)
python3 traits.py; python3 -c "..." > retry.json; python3 traits.py struct
python3 classify.py > classify.out
# clang-tidy (574 TUs, compile db subset in tidy_db/)
cat tidy_files.txt | xargs -P 16 -n1 ./tidy_one.sh   # checks: clang-analyzer-unix.MismatchedDeallocator, clang-analyzer-cplusplus.NewDelete, bugprone-undefined-memory-manipulation, cert-oop57-cpp, bugprone-suspicious-memory-comparison
# unmask experiment: copy TU to unmask/, delete the one "(void *)" at the site, compile with the entry's flags + -I<orig dir> -iquote <orig dir>
```
