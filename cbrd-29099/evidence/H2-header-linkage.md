# H2: header-scope objects whose linkage differs between C and C++

Survey axis H2 for CBRD-29099 (C sources compiled as C++). Repository: `/home/vimkim/gh/cb/develop`, HEAD `ee957d8b63` (develop). Build examined: `build_preset_debug_gcc` (g++ `-std=c++17 -g -fno-inline`, no `-O`, so the build is `-O0`).
Scratch and raw outputs: `/home/vimkim/.local/state/c-as-cpp-survey/headers/H2/`.

## Bottom line

- **No real per-TU state bug was found.** No header defines a mutable namespace-scope `static`, a mutable internal-linkage object, or a function-local static inside a header `static` function that is emitted in more than one TU. This was checked against the object files. (Consequence a: 0 findings.)
- **No address-identity hazard was found.** No code compares the address of a header-defined internal object. The 3 places that take such an address (`&NULL_LSA` x2, `&PGBUF_TEMP_LSA` x1) pass it to a function that copies the value. (Consequence b: 0 findings.)
- **No C/C++ linkage mismatch exists today.** The 6 true-C TUs include 69 repository headers. Only one of them, `storage_common.h`, defines namespace-scope objects, and they are explicitly `static` (`PEEK`, `COPY`). Every global data symbol in the C objects is defined in its own `.c`/`.y`/`.l` source. (Consequence e: 0 findings.)
- What exists is duplication only:
  - About 124 header-defined internal-linkage objects (all scalars or small PODs, plus 1 `std::string` and 2 `initializer_list`s) are copied into up to 346 TUs. In the debug build this is ~54 KB of `.rodata` per server library, about 2% of `libcubrid.so` `.rodata`.
  - At `-O2` the copies disappear because the constants fold, except where the address is taken.
  - There is 1 dynamically initialized header const (`cubbase::SYSTEM_CLASS_PREFIX`).
  - The known inline variable `worker_to_string` (C-17) puts about 69 KB of guarded init code into 147 TUs.
- Severity overall: **Low / Info**. The axis is clean for correctness. The main value is the hygiene fix (`inline constexpr`) and the documented dependency on C++ linkage rules.

## Counts and distribution

### Object-level census (decisive)

Commands: `census.py`, `census_all.py`, `summarize.py`, `report.py` (see Commands). These count local (`l`) `O` symbols from `objdump -t`, grouped by name. Section classes: `.rodata*` = ro, `.data.rel.ro*` = relro, `.data` = data, `.bss` = bss.

Per server library target, names that are local in 2 or more objects (`dups-<target>.tsv`):

| target | objects | dup names (all) | CUBRID-origin dup names | header-defined: names / bytes | third-party (tbb, std, pstl) |
|---|---|---|---|---|---|
| cubrid (`libcubrid.so`) | 328 | 154 | 127 | 121 ro + 1 bss / 53,520 B, +1,184 B relro (perf init lists) | 26 ro, 15,828 B |
| cubridsa | 393 | 165 | 142 | 113 ro + 1 bss / 53,426 B | 22 ro, 16,376 B |
| cubridcs | 272 | 124 | 101 | 72 ro + 1 bss / 13,136 B | 22 ro, 11,476 B |

All build objects (2,907 non-3rdparty `.o`, 43 targets, deduplicated by source file so that one `.c` built into several targets counts once): `all-by-source.tsv`.
- Local data names in 2 or more distinct sources: 204. Of these, 148 CUBRID ro (77,724 B), 4 relro (1,184 B), 25 data/bss (21.6 KB), and 26 third-party ro.
- Mapped to a definition site (`defsites-O.tsv`): **124 rows are header definitions**. Every one is `ro`, except `SYSTEM_CLASS_PREFIX` (bss, because it is dynamically initialized) and the 4 `perf_stats_*` relro symbols.
- **All 25 mutable (data/bss) duplicates are same-named `static` variables defined separately in different `.c` files, not in headers.** Examples: `static int rv;` in 12 SA-mode files such as `src/storage/heap_file.c:119` (under `#if !SERVER_MODE`), `static jmp_buf csql_Jmp_buf;` in `csql.c:207`, `csql_result.c:169` and `csql_session.c:58` (each file has its own setjmp/longjmp pair), and `Template_area` in `class_object.c:102` and `object_template.c:112`, which are separate "Schema templates" and "Object templates" areas. They are out of scope.

Linked-library confirmation (`so-local-dup-copies.txt`), from `nm cubrid/libcubrid.so`: `_ZL8NULL_LSA` 193 `r` copies, `_ZN6cubmemL17DEFAULT_ALIGNMENTE` 210, `_ZL4PEEK` 239, `_ZN7cubbaseL19SYSTEM_CLASS_PREFIXE` 3 `b`, and `worker_to_string` 1 `u` (unique global). For scale, `libcubrid.so` `.rodata` = 2,657,350 B and the header duplicates are ~2.0% of it, in debug only.

Top header duplicates, all distinct sources (count x size):

| bytes | TUs | size | object | definition |
|---|---|---|---|---|
| 2,768 | 346 | 8 | `cubmem::DEFAULT_ALIGNMENT` | `src/base/mem_block.hpp:47` `const size_t DEFAULT_ALIGNMENT = 8;` |
| 2,520 | 315 | 8 | `LOG_USERNAME_MAX` | `src/transaction/client_credentials.hpp:35` |
| 2,504 x4 | 313 | 8 | `NULL_LSA`, `MAX_LSA`, `NULL_LOG_PAGEID`, `MAX_LOG_LSA_PAGEID` | `src/transaction/log_lsa.hpp:117-124` (`constexpr`, so internal) |
| 2,184 | 273 | 8 | `cuberr::ER_EMERGENCY_BUF_SIZE` | `src/base/error_context.hpp:32` |
| 2,056 x4 | 257 | 8 | `LOGPB_HEADER_PAGE_ID`, `LOGPB_IO_NPAGES`, `LOGPB_BUFFER_NPAGES_LOWER`, `MAXLOGNAME` | `src/transaction/log_storage.hpp:51-88` |
| 1,312 x4 | 328 | 4 | `cubmem::MMON_*` | `src/base/memory_monitor_sr.hpp:92-110` (`static constexpr int`) |
| 1,240 | 155 | 8 | `PGBUF_TEMP_LSA` | `src/storage/page_buffer.h:267` `const log_lsa PGBUF_TEMP_LSA = {...};` |
| 1,056 x9 | 264 | 4 | `cubthread::LOG_*` | `src/thread/thread_manager.hpp:306-318` |
| 536 x23 | 134 | 4 | `REGU_VARIABLE_*`, `REGU_CONV_*` | `src/query/regu_var.hpp:218-252` |
| 407 x2 | 407 | 1 | `PEEK`, `COPY` | `src/storage/storage_common.h:1189-1190` `static const bool` |

Module distribution of header definitions (`sweep.tsv`: 162 namespace-scope non-`extern` object definitions in headers, including ones seen by only 1 TU): transaction 61, query 29, base 24, thread 11, loaddb 10, communication 8, xasl 6, storage 4, optimizer 3, connection 3, monitor 2, object 1. By extension and kind: `.hpp` with `const` 80, `constexpr` 36, `static` 19, `inline` 5; `.h` with `static` 12, `const` 6, `constexpr` 4. Anonymous namespaces in headers: **0** (`grep -rnE '^\s*namespace\s*(\{|$)'` over `src`/`include` headers).

### Dynamic-initialization census (consequence d)

Command: `sinit.py`, which reads the relocations inside `__static_initialization_and_destruction_0` and `_GLOBAL__sub_I_*` of each distinct `.o` (`sinit-census.tsv`).
- 189 of 581 distinct sources have a static initializer. The named targets touched in 2 or more TUs are:
  - `cubconn::statistics::worker_to_string` and its guard: 147 TUs.
  - `std::ios_base::Init`: 21.
  - `count_registry<daemon|worker_pool|connection>` registrars: 10 / 7 / 3. These come from `REGISTER_*` macros used in `.c` files, not headers.
  - `cubperf::statset_definition`: 6.
  - `worker_pool_impl<1>::stats::statdef`: 3.
- Internal objects show up as `.bss+off`. For them `objdump -dr` of `identifier_store.cpp.o` confirms that `SYSTEM_CLASS_PREFIX` is built by `basic_string(char const*)` and its destructor is registered with `__cxa_atexit`.
- The `perf_stats_*_definition_init_list` backing arrays live in `.data.rel.ro.local` and are **not** referenced by the static initializer of `log_recovery.c.o` (only `.bss+0x3c` is), so they are constant-initialized.

### Weak and unique (inline or template) objects shared by 2 or more TUs (`weak-objects.tsv`)

| symbol | TUs |
|---|---|
| `worker_to_string` (640 B) and guard | 147 |
| `count_registry<daemon>::m_head` | 11 |
| `count_registry<worker_pool>::m_head` | 9 |
| `count_registry<connection>::m_head` | 4 |
| `cubcompress::lz4_stream()::context` | 5 |
| `parallel_query::err_messages_with_lock::s_no_logging` | 5 |
| `worker_pool_impl<1>::stats::statdef` | 4 |
| `cubstorage::bestspace_registry::TLS_cache` | 3 |
| `worker_manager_global::get_manager()::instance` | 2 |
| `bestspace::size_to_tier()::threshold` | 2 |
| `oos_log::oos_log_get_file()::s_fp` | 2 |
| `oos_log::oos_current_level` | 2 |
| `tp_conversion_ignore_trailing_space()::value` | 2 |

All of these are single instances, as intended.

### Function-local statics in internal-linkage functions

There are 188 `_ZZL…` local objects (for example `pt_find_keyword()::kinfo` and `show_meta.c` `metadata_of_*()::md`). **Every one is in a single `.c` file. None comes from a header `static` or `STATIC_INLINE` function.** C-compiled objects show only `__PRETTY_FUNCTION__.N` duplicates (generated code). The header `static inline numeric_repr_disk_size_by_precision` (`src/query/numeric_opfunc.h:360-369`, a `static const int size_by_precision[41]`) is deliberately written to be C-neutral ("Plain C: dbtype_function.c is compiled as C") and is emitted only in `object_primitive.c.o`.

Duplicated header `static` functions (`F`, 2 or more distinct sources): 217 names, 532,836 B of text at `-O0 -fno-inline`. Examples: `prm_get_bool_value` 183 TUs, `db_make_*`/`db_get_*` (`dbtype_function.i`-style inlines), `perfmon_*`. This is the same in C and C++ and holds no state. It is noted for size only.

### Optimized build check

`heap_file.c`, `log_manager.c` and `query_executor.c` were compiled with the compile_commands flags (minus `-g` and `-fno-inline`) to assembly on stdout:

| TU | local `_ZL` / `_ZN..L` objects at `-O0` | at `-O2` |
|---|---|---|
| `heap_file.c` | 100 | 4 (all its own file statics) |
| `log_manager.c` | 111 | 5 (only `NULL_LSA` survives, because `&NULL_LSA` is passed at `log_manager.c:958`) |
| `query_executor.c` | 114 | 0 |

So the `.rodata` duplication is a debug-build effect. In release it is limited to ODR-used objects.

## Findings

### H2-1: Low, Verified. Header `const std::string` is copied and dynamically initialized in 3 TUs

- `src/object/identifier_store.hpp:36` `const std::string SYSTEM_CLASS_PREFIX = "_db";`, inside `namespace cubbase`.
- `nm`: `_ZN7cubbaseL19SYSTEM_CLASS_PREFIXE` is a 32 B `b` symbol in `identifier_store.cpp.o`, `schema_information_schema.cpp.o` and `schema_system_catalog.cpp.o`, in each of `cubrid`, `cubridsa` and `cubridcs`. `libcubrid.so` has 3 `b` copies.
- Each copy calls `std::string(const char*)` at load time and registers its destructor with `__cxa_atexit`, as seen in the `objdump -dr` of `identifier_store.cpp.o` static init.
- Only `identifier_store.cpp:44-45` reads it (`check_identifier_is_valid`). The other 2 copies are dead. There is no current SIOF: the static `identifier_store` objects in `schema_system_catalog.cpp:142-143` and `schema_information_schema.cpp:60` do not call `check_identifier_is_valid` during construction. Any future call made during static init from another TU would read an unconstructed string. This is the latent SIOF exposure, and the copy at exit has the same exposure.
- Why it is C++-specific: in C++ a namespace-scope `const` has internal linkage, so this silently produces 3 objects instead of a duplicate-symbol link error. A non-literal type also forces dynamic initialization.
- Fix: `inline constexpr std::string_view SYSTEM_CLASS_PREFIX = "_db";`, or move the constant into `identifier_store.cpp`.

### H2-2: Low/Info, Verified. Quantifies C-17: `worker_to_string` init code is in 147 TUs

- `src/connection/connection_statistics.hpp:92` `inline std::pair<std::string, std::string> worker_to_string[...] = {...};`.
- There is one `u` instance (640 B), so there is no state duplication.
- The guarded initializer is in 147 distinct TUs. For 112 of them it is the only reason the TU has a static initializer. Those 112 carry 603-662 B of init code each (`__static_initialization_and_destruction_0` + `_GLOBAL__sub_I` + `__tcf_0`), 68,776 B in total, plus one `.init_array` entry per TU. `libcubrid.so` `.init_array` is 1,760 B, which is 220 entries.
- The array is also non-const (mutable) for no apparent reason.
- Fix: as C-17 suggested, `inline constexpr std::pair<std::string_view, std::string_view>` (or `const char*` pairs) gives constant initialization, no guard and no destructor. Alternatively, move the definition to a `.cpp`.

### H2-3: Low, Verified. About 124 header-defined internal-linkage constants copied into up to 346 TUs

- These are scalar or POD `const`/`constexpr`/`static const` objects at namespace scope; see the table above.
- Header-defined objects make up ~54 KB of `.rodata` in each of `libcubrid.so`/`libcubridsa.so` and ~13 KB in `libcubridcs.so`, in debug. At `-O2` it is about 0 (see the optimized build check).
- No address comparisons were found:
  - `grep -rnE '(==|!=)\s*&\s*(NULL_LSA|MAX_LSA|PGBUF_TEMP_LSA)'` returns 0 hits.
  - The only address uses are `log_page_buffer.c:751` and `log_manager.c:958` (`LOG_RESET_PREV_LSA (&NULL_LSA)`, which copies `*lsa` at `log_append.cpp:161-165`) and `disk_manager.c:819` (`&PGBUF_TEMP_LSA`, which `fileio_set_page_lsa` copies).
- Technical ODR point, C++-only, benign:
  - Inline functions in headers ODR-use these internal objects by binding a reference to them, so each TU's inline definition names a different entity. This is ill-formed NDR by [basic.def.odr], because the exception for internal const objects requires that they are not ODR-used.
  - Sites: `src/transaction/log_lsa.hpp:200` (`return *this == MAX_LSA;`), default member initializers such as `log_recovery_redo.hpp:40,57`, `log_reader.hpp:133` and `thread_entry.hpp:377`, `log_storage.hpp:195-214` constructor initializers, and `log_prior_inflight_ring.hpp:102,152,171` (`store (NULL_LSA, …)`). In total there are 28 header references to `NULL_LSA`/`MAX_LSA`/`PGBUF_TEMP_LSA`/`SYSTEM_CLASS_PREFIX` outside their definitions.
  - In practice the linker keeps one COMDAT copy, which points at one TU's equal-valued constant, so there is no observable effect.
- Why it is C++-specific: these definitions are only legal because C++ gives `const` internal linkage. In C they would be multiple definitions.
- Fix:
  - Mechanical: `const T X = v;` becomes `inline constexpr T X = v;` (C++17). This gives one entity, removes the ODR technicality, and has no `.rodata` copies in debug.
  - Integer flag families such as `REGU_VARIABLE_*` and `cubthread::LOG_*` could also become `enum : int`.

### H2-4: Low, Verified. `.h` headers contain C++-only, non-static namespace-scope const definitions (C-compatibility trap)

- `src/transaction/log_2pc.h:41-43` (`const int LOG_2PC_NULL_GTRID = -1;`, `const bool LOG_2PC_OBTAIN_LOCKS = true;` …).
- `src/transaction/log_impl.h:195-196` (`const TRANID LOG_SYSTEM_WORKER_FIRST_TRANID = NULL_TRANID - 1;`).
- `src/storage/page_buffer.h:267` (`const log_lsa PGBUF_TEMP_LSA = {…};`).
- `src/query/scan_manager.h:943-946` (`constexpr`).
- These rely on C++ internal linkage. If 2 C TUs included one of them, the link would fail on duplicate definitions (initialized definitions are never "common"). If 1 C TU did, it would export a global symbol that clashes with nothing today but still differs from the C++ internal copies.
- Today none of these headers is in the include closure of the 6 true-C TUs (`c-tu-headers.txt`: 69 headers, intersected with the definition sweep gives only `storage_common.h`, whose objects are explicitly `static`). `nm` of the C objects shows no header-origin global `R`/`D`/`B` symbols. Most of these headers already need C++ for other reasons (for example `log_lsa.hpp` constexpr). So this is a latent trap only.
- Fix: the same `inline constexpr` conversion as H2-3, or `static const` if the header must stay C-includable, as `storage_common.h:1189` already does.

### H2-5: Info, Verified. Header `static const std::initializer_list` is duplicated in 2 TUs (constant-initialized)

- `src/transaction/log_recovery_redo_perf.hpp:52` and `:86`: `static const cubperf::statset_definition::init_list_t perf_stats_main_definition_init_list { cubperf::stat_definition (…), … };`, where `init_list_t = std::initializer_list<stat_definition>` (`src/base/perf.hpp:145`).
- There are 2 copies, in `log_recovery.c.o` and `log_recovery_redo_parallel.cpp.o`: 400+16 B and 160+16 B in `.data.rel.ro.local` each. The `_ZGR…_` symbols are the backing arrays.
- They are constant-initialized: `log_recovery.c.o` static init does not reference them. Only `log_recovery.c:4078` uses them. Effect is size only.
- Fix: move them into `log_recovery.c`, or use `inline const` (C++17).

### H2-6: Info, Verified. Correctness depends on C++ vague linkage (single instance across TUs)

The following are correct only because the C++ rules make them one object per process. Under C semantics (`static inline` or a header `static`) each TU would get its own copy, or C99 6.7.4p3 would make the construct ill-formed:
- `src/object/object_domain_convert.h:116-121` `inline bool tp_conversion_ignore_trailing_space () { static bool value = prm_get_bool_value (PRM_ID_IGNORE_TRAILING_SPACE); return value; }`. Its comment requires a process-wide snapshot ("The IGNORE_TRAILING_SPACE value the first conversion of the process saw"). Verified as one `u` symbol shared by `object_domain.c` and `object_domain_convert.cpp`.
- `src/base/count_registry.hpp:42` `inline static count_registry *m_head`. This is an intrusive list built across TUs by `REGISTER_*` registrars (`thread_manager.hpp:508-510`).
- `src/storage/oos_log.hpp:50` `inline std::atomic<OosLogLevel> oos_current_level`.
- `src/storage/bestspace.hpp:637` `inline static thread_local registry_cache TLS_cache`.
- The function-local statics in inline or template functions listed in the weak-object table.

There is no defect today. All headers involved are C++-only, and the 3 server libraries are not loaded into one process together, so default-visibility `u` symbols cannot split. Record this as a constraint: these headers must never be compiled as C or with `-fvisibility=hidden` across DSOs without revisiting them.

### Checked, not findings

- **(a) Mutable header statics: 0.** The sweep found no namespace-scope `static` non-const object in any header. The object census found no header-origin `data`/`bss`/`tls` local object except the const `SYSTEM_CLASS_PREFIX`. Function-local statics in header code are either in inline or template functions (single instance, H2-6) or under inactive `#if`: `src/base/cycle.h:489` is MIPS-only, and `src/heaplayers/*` is not included by any compiled TU.
- **(b) Address identity: 0.** See H2-3. Header `const char*` constants exist only as `inline constexpr` (`src/base/cgroup.hpp:34-35`, `src/base/resources.hpp:38`), so they are one entity.
- **(c) Large tables:** `src/base/ksc5601.h` and `src/base/jisx0212.h` hold ~70 KB of `static const` tables (for example `ksc5601_2charset[8227]`, 16,454 B, and `jisx0212_2charset[6067]`, 12,134 B). They are included only through `charset_converters.h`, which only `src/base/intl_support.c:40` includes, so they appear in 1 object per library and are not duplicated.
- **(d) Non-constant initializers:** apart from H2-1 and H2-2, every duplicated header const is in `.rodata`, which means it is constant-initialized. Examples include `lockfree::tran::INVALID_TRANID = std::numeric_limits<id>::max ()` (`lockfree_transaction_descriptor.hpp:50`) and `CRITICAL_SECTION_COUNT = STATIC_CAST (int, CSECT_LAST)` (`critical_section.h:81`).
- **(e) C vs C++ TUs:** 0 mismatches (see the bottom line). The C objects' global data, for example `g_msg`, `msg_ptr` and `is_dblink_query_string` in `csql_lexer.l:108-113`, and `timezones`/`tz_countries` in generated `timezones.c`, are defined in their own sources. Headers only declare them `extern`, for example `csql_grammar.y:110-112` and `csql_grammar_scan.h:63,80`.

## Commands (exact)

All commands were read-only on the repository. Scripts are in `/home/vimkim/.local/state/c-as-cpp-survey/headers/H2/`.

```sh
S=/home/vimkim/.local/state/c-as-cpp-survey/headers/H2
# 0. GCC emission check (scratch only): unreferenced internal consts are emitted at -O0, and _ZL marks internal linkage
g++ -std=c++17 -g -c $S/t.cpp -o $S/t.o && nm -S $S/t.o
# 1. per-target local-object census (objdump -t, 'l' + 'O'), then grouping
python3 $S/census.py $S/census.json
for t in cubrid cubridsa cubridcs; do python3 $S/report.py $S/census.json $t 2 > $S/dups-$t.tsv; done
# 1b. all objects, deduplicated by source file; map to definition sites
python3 $S/census_all.py $S/census_all.json
python3 $S/summarize.py $S/census_all.json > $S/all-by-source.tsv
#     (inline python in the session wrote defsites-O.tsv: grep -rnwE <name> over src/include headers, filtered to definition shape)
# 1c. dynamic-init census and weak/unique objects
python3 $S/sinit.py $S/sinit.json > $S/sinit-census.tsv
#     weak-objects.tsv: nm -S --defined-only per distinct .o, types V/u/v, count >= 2
objdump -dr --no-show-raw-insn -C build_preset_debug_gcc/cubrid/CMakeFiles/cubrid.dir/__/src/object/identifier_store.cpp.o   # static init of SYSTEM_CLASS_PREFIX
nm cubrid/libcubrid.so | awk '$2 ~ /^[rdb]$/ {print $2,$3}' | sort | uniq -c | sort -rn > $S/so-local-dup-copies.txt
# 2. source sweep (heuristic namespace-scope parser) plus greps
python3 $S/sweep.py > $S/sweep-raw.tsv; grep -v '\bextern\b' $S/sweep-raw.tsv > $S/sweep.tsv
grep -rnE '^\s*namespace\s*(\{|$)' src include --include=*.h --include=*.hpp --include=*.i --include=*.ipp
grep -rnE '(==|!=)\s*&\s*(NULL_LSA|MAX_LSA|PGBUF_TEMP_LSA)\b' src
# 4. true-C TUs: include closure (gcc -E -M to stdout, compile_commands flags minus -o/-MD/-MF/-MT, CCACHE_DISABLE=1) and nm
#     -> c-tu-headers.txt, c-tu-headerset.txt; nm -S --defined-only on csql_grammar.c.o, csql_lexer.c.o, dbtype_function.c.o, cm_broker_jni.c.o, timezones.c.o, gencat.c.o
# optimized check: compile_commands flags minus -g/-fno-inline, plus -O0|-O2 -S -o - (stdout), count local .type @object
```

## Limitations

- Only the debug GCC build was examined at object level. The `-O2` statements rest on 3 TUs compiled to assembly on stdout. No release `.so` was measured.
- The census sees only objects that GCC emits. At `-O0` it emits every namespace-scope internal const (verified with `t.cpp`), but not unreferenced `static inline` functions, so function-local statics in unused header functions are invisible to it. The text sweep covers them, and none were found.
- `sweep.py` is a heuristic. For example it missed `connection_statistics.hpp:92`, because the array bound contains `(`. The object census and the targeted greps are authoritative, and the sweep only adds headers included by at most 1 TU.
- The mapping from definition site to symbol uses the last name component. Names defined in both a header and a `.c` would be misattributed. Manual checks of every mutable entry found none.
- Windows (`#if defined (WINDOWS)`) paths, for example `log_commit_batch.hpp:181` `inline commit_batch_window commit_batch;`, were not built and were not assessed at object level.
