# H3: Macros that redefine C++ keywords, std names, or common identifiers, and the include-order sensitivity they cause

Repository: `/home/vimkim/gh/cb/develop`, HEAD `ee957d8b63` (develop). Build data: `build_preset_debug_gcc/compile_commands.json` (1545 entries; 1533 use g++), GCC 11.5.0, libstdc++ 11.
Scratch and raw evidence: `/home/vimkim/.local/state/c-as-cpp-survey/headers/H3/` (written `$H3/` below).
Context: Epic CBRD-29099. The prior survey's B-10 (`my-cubrid-docs/cbrd-29099/evidence/B-memory-ops.md:205-215`) covered `#define new` at info level only. C++ exception topics are cross-referenced to CBRD-29093.

## 0. Summary

| ID | Severity | Status | One line |
|---|---|---|---|
| H3-1 | **Medium** | Verified | Server `#define new` drops C++17 extended alignment: 6 `alignas(64)` allocations get 16-byte `malloc` memory in the server. SA uses the aligned `operator new`. |
| H3-2 | **Medium** | Verified | Server `new` calls a `noexcept` allocator, so it returns NULL on OOM. SA, CS and ASan-server builds throw instead. That is 201 rewritten sites in 70 files, and 157 sites in 56 files are also compiled in SA/CS. |
| H3-3 | Low | Verified (front end and the standard; not run) | No placement `operator delete(void*, const char*, int)` exists, so a constructor that throws under server `new` leaks the block. Concrete instance: `log_prior_inflight.cpp:172` with `lockfree_transaction_table.cpp:44-47`. |
| H3-4 | **Medium** | Verified | `mprec.h` has unconditional `#define ratio _Jv_ratio` (and `cmp`, `diff`, ...). It renames `std::ratio` inside `<ratio>`/`<chrono>` in 5 source files (7 TU objects), depending on include order. |
| H3-5 | Low | Verified | The `malloc/calloc/realloc/strdup/free` macros have no ordering rule. 206 of 328 server TUs first enter libstdc++ or third-party headers after them. Measured effect on library code today: 0 expansions. That holds only because of libstdc++ 11 content and pre-included headers, so it is fragile. |
| H3-6 | Low | Verified | The `memory_wrapper.hpp`-last rule is 100% compliant: 320 of 320 server TUs, and lea_heap.c is exempt. A violation is not always caught at compile time: `<sstream>` compiles and silently rewrites `new` in libstdc++ templates. |
| H3-7 | Low | Verified | Members named `malloc`/`free` (heaplayers) need an `#undef malloc/free` workaround. Rewriting them is a compile error, so it is caught. No ODR divergence was found. |
| H3-8 | Low | Verified | A TU-local `#define strlen(s1) ((int) strlen(s1))` appears in 44 sources. In 3 TUs it reaches header code, including a `%zu` vararg that receives an `int`. |
| H3-9 | Low | Verified | The public `dbi.h` (`dbi_compat.h:30-32`) has `#define bool char` for C clients. The library is now C++ with a real `bool`. |
| H3-10 | Low | Verified (demo) | SA/CS TU-local stubs `#define pthread_mutex_lock(a) 0` (21 files) would turn libstdc++'s `__gthread_mutex_lock` into `return 0` if `<mutex>` came later. Today this is caught only by accident. |
| H3-11 | Low | Suspected, not C++-specific | Mixing tracked and untracked blocks relies on a tail magic number. On a false match, `stat_mem_usage[stat_id]` is indexed with garbage in release builds. |
| H3-12 | Info | Verified | Other macros are inactive on Linux or harmless: Windows/AIX/Solaris shims in porting.h, `inline` (MSVC), `NULL`, `static_assert` (C only), `likely`/`unlikely`. A comment table also contradicts itself. |

## 1. Inventory

Method: `grep -rnE '^\s*#\s*define\s+(<~300 keyword/std/libc names>)\b' src` (`$H3/grep_define_kw_all.txt`, 248 hits: 80 in headers, 168 in sources; 89 of them are `pthread_*`). Then every lowercase macro defined in a project header (282 names, `$H3/lower_macro_names.txt`) was cross-checked against identifiers used in libstdc++ 11 and `build_preset_debug_gcc/3rdparty/include` code. That finds 48 colliding names (`$H3/lower_macro_collisions.txt`). Guards were resolved with `$H3/tools/ifstack.py`.

### 1a. Active in Linux g++ (C++) builds, defined in project headers

| # | Macro | Location | Guard | Seen by | Collides with |
|---|---|---|---|---|---|
| 1 | `new` -> `new(__FILE__, __LINE__)` | `src/base/memory_wrapper.hpp:81` | `!WINDOWS && SERVER_MODE && !CUB_ADDRESS_SANITIZER` (`:34`, `:63`) | 320 of 340 server TUs | keyword `new` |
| 2-6 | `malloc(sz)`, `calloc(num,sz)`, `realloc(ptr,sz)`, `strdup(str)`, `free(ptr)` -> `cub_*` | `src/base/memory_cwrapper.h:201-205` | `!WINDOWS && SERVER_MODE` (`:38`, `:43`) | 328 of 340 server TUs | `std::malloc/free/...`, members named `malloc`/`free` |
| 7-25 | `Balloc Bfree multadd s2b lo0bits hi0bits i2b mult pow5mult lshift cmp diff ulp b2d d2b ratio tens bigtens tinytens` (19 object-like renames) | `src/base/mprec.h:341-360` (`cmp` `:351`, `ratio` `:356`) | include guard only, so all modes | 5 sources: dtoa.c, mprec.c, object_domain.c, object_domain_convert.cpp, util_common.c | `std::ratio` (verified hit, H3-4); `cmp` (tbb identifier, not hit) |
| 26-27 | `likely(x)`, `unlikely(x)` | `src/base/porting.h:1136-1141` | `__GNUC__` / else | almost all TUs | C++20 `[[likely]]`/`[[unlikely]]` appear in libstdc++ (`numeric:239`, `variant:424`), but they are not followed by `(`, so they are not expanded. Safe. |
| - | `MIN`, `MAX`, `DIM` | `include/system.h:232-238` | none | all | uppercase; no std collision |
| - | `INLINE`, `STATIC_INLINE`, `THREAD_LOCAL_TRIVIAL`, `THREAD_LOCAL`, `RESTRICT` | `porting_inline.hpp:36-54`, `heaplayers.h:41-66`, `db_multi_threads_connections.h:31-46` | per compiler | all | not std names |

Count: **27** keyword or std-name macros are active in Linux header code. 6 of them are server-only memory macros, and 19 are mprec renames.

### 1b. TU-local definitions in sources (all compiled as C++)

| Macro | Where | Count | Notes |
|---|---|---|---|
| `strlen(s1)` -> `((int) strlen(s1))` | 44 sources, e.g. `src/communication/network_interface_sr.cpp:109`, `src/object/schema_manager.c:85` | 44 | most are under `#if defined (SUPPRESS_STRLEN_WARNING)`, which is always on (`porting.h:467-468`). See H3-8. |
| `pthread_mutex_{init,destroy,lock,unlock,trylock}` stubs | 21 sources, e.g. `src/storage/page_buffer.c:98-103` | ~87 | `!SERVER_MODE`. See H3-10. |
| `malloc`, `free` (redefined) | `src/heaplayers/customheaps.cpp:144-145` | 2 | unconditional, at end of file. See H3-7. |
| `min`, `max` | `src/broker/shard_proxy_io.c:48-53` | 2 | `#ifndef min`; no include follows |
| `assert` | `src/base/lock_free.c:132` (UNITTEST only), `src/heaplayers/malloc_2_8_3.c:1203,1211` | 3 | |
| `MIN`, `ABS`, `ROUND`, `FLOOR`, `TRUE`/`FALSE`, `DEBUG`, `wait` | stack_dump.c:73, tz_*.c, string_opfunc.c:166, numeric_opfunc.c:96, db_date.c:58, broker_*.c, dynamic_load.c:72,358 | ~14 | uppercase or TU-local; `wait` is non-Linux only |

### 1c. Defined but inactive in Linux C++ builds

* Windows: `porting.h:123-158` (`log2 sleep usleep mkdir getpid snprintf strcasecmp strncasecmp lseek fseek ftruncate strdup strtok_r strtoll strtoull stat fstat ftell fileno vsnprintf printf fprintf strtof mktime strndup`), `porting.h:513,516` (`atoll`, `llabs`), `porting.h:538+` (`pthread_*`), `cm_portable.h:34-38`, `dbi_compat.h:36-37` (`int32_t`, `int64_t`; MSVC).
* MSVC only: `src/heaplayers/locks/spinlock.h:43` and `spinlock-old.h:45` define `#define inline __forceinline`.
* AIX: `porting.h:443` (`ceil`) and `:526` (`malloc`). Solaris: `porting.h:410-421` (`wcs*`). Big-endian: `src/storage/byte_order.h:150-182` (`ntoh*`/`hton*`).
* C only: `dbi_compat.h:31` `#define bool char` (H3-9) and `porting.h:797-799` `#define static_assert(a, b)`.
* Never active: `porting.h:474` (`strlen`, in the `#else` branch of `#if 1`), `heaplayers/.../freelistheap.h:34` (`NULL`, under `#ifndef NULL`), `porting.h:437` (`err`, because `config.h:38` defines `HAVE_ERR_H 1`).
* Windows GUI: `win_tools/cubridtray/*.cpp` `#define new DEBUG_NEW` (5 files, MFC).

### 1d. `#undef` and escape workarounds (`$H3/grep_undef.txt`)

* `src/heaplayers/customheaps.cpp:27-32`: includes `memory_wrapper.hpp` "LAST", then immediately `#undef malloc` and `#undef free` so that `th->malloc (sz)` and `th->free (ptr)` (`:76,87,129,140`) compile. Redefines them at `:144-145`.
* `src/base/memory_wrapper.cpp:53-54`: `return (malloc) (size);`. The parentheses stop the function-like macro from expanding.
* `src/base/memory_wrapper.hpp:27-31`: `placement_new()` exists because `new (p) T` cannot be written after the macro. It has 53 call sites in src.
* Others: `porting.c:65,1050` (AIX), `dynamic_load.c:389` (`wait`), `lock_free.c:126` and `malloc_2_8_3.c:1209` (`assert`), `cm_broker_admin.c:32` (`INT64`), `error_code.h:45` (`NO_ERROR`).
* External: libstdc++ `<cstdlib>:94-112` itself contains `#undef calloc`, `#undef free`, `#undef malloc` and `#undef realloc` (relevant to H3-5).

## 2. Include-order rule and measured compliance

### 2a. Documented rules

* `src/base/memory_wrapper.hpp:37-46` says it "must locate at the end of including section". It also says that `memory_cwrapper.h` can be included "ANYWHERE", and in header files.
* `src/base/memory_cwrapper.h:27-36` has the same table, except that it says `memory_wrapper.hpp` "CANNOT INCLUDE" in SOURCE FILE, while `memory_wrapper.hpp:45` says "CAN INCLUDE". The two copies contradict each other (Info).
* `src/AGENTS.md:67-71` documents the CI check in `.github/workflows/check.yml:216-292` (`memory-monitor-check`). The check is textual. It runs only on changed `.c`/`.cpp` files whose basename appears in `cubrid/CMakeLists.txt`, and requires `memory_wrapper.hpp` to be the last `^#include` plus the `// XXX: SHOULD BE THE LAST INCLUDE HEADER` comment.
* **No rule and no check exists for `memory_cwrapper.h`**, even though it defines `malloc`, `calloc`, `realloc`, `strdup` and `free` as macros in server builds.

### 2b. Measurement method

For all 1533 g++ entries: the compile_commands command with `-c -o -MD -MF -MT -MQ` removed and `-E -H -o /dev/null` added, run in the entry directory with `CCACHE_DISABLE=1` and `xargs -P 32`. All exit codes were 0. The `-H` tree was then parsed by `$H3/tools/analyze.py`. The macro point is the end of the `memory_cwrapper.h` or `memory_wrapper.hpp` subtree (all their own `#include`s precede the `#define`s). A header is "late" if it is first entered after that point.

### 2c. Results: `#define new` (memory_wrapper.hpp)

* Textual (`$H3/textual_rule.txt`): 335 sources include it. 334 have it as the last `#include`. The exception is `src/heaplayers/lea_heap.c:40`, which is followed by `:116 #include "malloc_2_8_3.c"` and is exempted by CI. 0 headers include it.
* `-H` (`$H3/w_new_compliance.tsv`): 320 of 340 server TUs see it.
  * Late libstdc++ headers: **0**. Late third-party: **0**. Late project headers: **0**.
  * Only `lea_heap.c` has late headers: `malloc_2_8_3.c` and libc `sys/mman.h`/`fcntl.h`. `$H3/exp` preprocessing showed no `new(`/`cub_*` expansion inside `malloc_2_8_3.c`.
* SA: 262 of 391 TUs see the header, and CS: 282 of 546. The macro is inactive there.

### 2d. Results: `malloc/calloc/realloc/strdup/free` (memory_cwrapper.h)

From `$H3/cw_late_summary.txt` and `$H3/cw_violations_per_tu.tsv`:

* 328 of 340 server TUs see the macros. **206 TUs** first enter at least one libstdc++ header (205 TUs) or third-party header (174 TUs) after them. 222 TUs do the same with libc/sys headers, and 237 with project headers.
* How the macros first become defined:
  * `memory_wrapper.hpp` (89 TUs)
  * `memory_alloc.h` (31)
  * `dbtype.h > memory_alloc.h` (24)
  * `log_impl.h > connection_globals.h > ...` (15)
  * others
* Late TUs per module (violating/total):

| query | storage | transaction | base | sp | connection | compat | loaddb | xasl | object | thread | communication | executables | method | monitor | session | optimizer | heaplayers |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 64/71 | 31/39 | 29/32 | 17/72 | 11/13 | 9/17 | 6/11 | 6/9 | 6/6 | 5/11 | 5/12 | 4/7 | 3/4 | 3/10 | 2/5 | 2/2 | 1/3 | 0/2 |

* Top late-include edges (project header -> first late std/third-party header; number of TUs):

| TUs | Edge |
|---|---|
| 162 | `compressor.hpp` -> `lz4.h` |
| 160 | `concurrency_slot.hpp` -> `<list>` |
| 159 | `resources.hpp` -> `<optional>` |
| 159 | `transaction_transient.hpp` -> `<forward_list>` |
| 158 | `resources.hpp` -> `<set>` |
| 156 | `concurrency_slot.hpp` -> `<queue>` |
| 155 | `memory_hash.h` -> `<math.h>`/`<cmath>` |
| 154 | `log_impl.h` -> `<unordered_set>` |
| 153 | `thread_waiter.hpp` -> `<condition_variable>` |
| 147 | `compressor.hpp` -> `<variant>` |
| 145 | `thread_worker_pool_impl.hpp` -> `<sstream>` |
| 135 | `error_context.hpp` -> `<stack>` |
| 111 | `string_regex.hpp` -> `<regex>` and `re2/re2.h` |
| 85 | `packet_buffer.hpp` -> `<deque>` |
| 81 | `receiver.hpp` -> `<mutex>` |
| 76 | `btree_unique.hpp` -> `<map>` |
| 6 | `connection_worker.hpp` -> `tbb/concurrent_queue.h` |
| 2 | openssl headers |

## 3. Consequences

### 3a. Effect of the macros on library code in the current server build

Measured over all 340 server TUs by piping `g++ -E` output into `$H3/tools/count_expansions.py`, which attributes each `new("` and `cub_*(` token to its originating file through line markers. Raw output is in `$H3/ee/*.json`.

| Origin | `new(__FILE__,__LINE__)` | `cub_alloc` | `cub_calloc` | `cub_realloc` | `cub_strdup` | `cub_free` |
|---|---|---|---|---|---|---|
| TU source file | 201 sites / 70 TUs | 663 / 102 | 73 / 26 | 71 / 42 | 78 / 27 | 1456 / 115 |
| project headers | 0 | 0 | 0 | 0 | 0 | 5 (only `px_query_job.hpp:132`, in 5 TUs) |
| libstdc++, third-party, libc | **0** | **0** | **0** | **0** | **0** | **0** |

So the 206 late-including TUs are harmless today. Three facts keep them harmless, and none of them is enforced:

1. libstdc++ 11 headers contain no `malloc(`/`free(` call tokens except `ext/malloc_allocator.h:133,151` (`std::malloc`, `std::free`), and no TU includes that header. GCC 14 (`/opt/rh/gcc-toolset-14`) is the same.
2. `memory_cwrapper.h:39-59` includes `<stdlib.h>` (which is libstdc++'s wrapper that includes `<cstdlib>`), `<string.h>` and `<malloc.h>` before `:201`. So the libc declarations of `malloc`/`strdup`/`free` and the `#undef`s in `<cstdlib>` are always processed first.
3. In SERVER_MODE, `memory_monitor_sr.hpp:28-35` pulls in tbb `concurrent_unordered_map` and 41 libstdc++ headers before any macro is defined: `algorithm atomic functional memory new string thread tuple unordered_map vector ...` (`$H3/exp/e1.H`).

### 3b. What would happen without those protections (`$H3/exp/results.txt`, `$H3/exp/e1_matrix.txt`)

All experiments use the server compile flags (`$H3/srvflags.txt`) with `-fsyntax-only`.

| Experiment | Result | Kind |
|---|---|---|
| e2: `memory_cwrapper.h`, then `<ext/malloc_allocator.h>` | `error: 'cub_alloc' is not a member of 'std'` | compile-time |
| e4: `malloc` macro defined before `<cstdlib>` is first entered | `<cstdlib>` silently `#undef`s it, and the wrapping disappears for the rest of the TU. `strdup` is not undefined, so you get a tracked `strdup` and an untracked `free`. | silent (impossible today because of point 2) |
| e5: a class with members `free`/`malloc` declared after the macros | `expected identifier before string constant` | compile-time |
| e1: `memory_wrapper.hpp`, then `<map>`, `<set>`, `<regex>`, `<variant>`, `<forward_list>` | placement-`::new` syntax errors | compile-time |
| e1: `memory_wrapper.hpp`, then `<sstream>` | **compiles**. 6 `new` tokens in `bits/locale_facets.tcc:62,89,98,103`, `basic_ios.tcc:74` and `ostream.tcc:338` become `new("…",line)`, which is the noexcept, NULL-returning form. | **silent** |
| e1: `<list>`, `<deque>`, `<optional>`, `<mutex>`, `<memory>`, `<functional>`, `<queue>` after `new` | compile; no `new` tokens are expanded | none |

### 3c. Members and methods named like the macros (`$H3/grep_member_calls.txt`, `$H3/odr_candidates.txt`)

* Heaplayers declares `inline void *malloc (size_t)` and `inline void free (void *)` in 7 headers: `mallocheap.h:55,76`, `freelistheap.h:43,54`, `addheap.h:32,38`, `sizeheap.h:58,65`, `obstackheap.h:106,136`, `zoneheap.h:73,80`, `lockedheap.h:32,37`. `mallocheap.h:60,70,84` calls `::malloc`/`::free`.
  * In every TU these headers are entered before `memory_cwrapper.h`. customheaps.cpp is the only user.
  * A late inclusion would be a compile error (see e5), not silent double tracking.
* `customheaps.cpp` needs `#undef malloc/free` (`:31-32`) for its `th->malloc/free` calls.
* `px_query_job.hpp:132` `free (m_px_stats)` in the inline `~trace_context()` becomes `cub_free` in all 5 server TUs, including px_thread_safe_queue.cpp. In that TU the header is entered before the macro, but it reaches `memory_cwrapper.h` itself via `xasl.h` at `:33`, before line 132. So there is no ODR divergence.
* No `std::free`/`std::malloc` calls exist in src. `::malloc`/`::free` appear only in mallocheap.h. `free` is never used as a function value: the only hits are variables named `free` at `vacuum.c:435-443,639-643` and `disk_manager.c:1407`, which are not expanded because no `(` follows.

### 3d. Accounting when wrapped and unwrapped allocations mix

* `cub_alloc` (`memory_cwrapper.h:91-112`) adds 16 bytes and writes `{allocated_size, stat_id, magic "MMON"}` at `ptr + malloc_usable_size - 16` (`memory_monitor_sr.hpp:66-70, 201-204, 226-265`).
* `cub_free` (`memory_cwrapper.h:80-87`) runs `sub_stat`, which only subtracts when the tail magic matches (`memory_monitor_sr.hpp:268-297`).
* Global `new`/`delete` are replaced in `memory_wrapper.cpp:92-240`. Every `delete` form calls `cub_free`, so STL allocations and `new(__FILE__,__LINE__)` allocations both go through the same path.

What this means:

* (a) An untracked block freed through `cub_free` is safe unless its tail matches the magic (H3-11).
* (b) A tracked block freed through an unexpanded `free` only drifts the counters. No crash. No such site was found.
* (c) No accounting mismatch is caused by the macros reaching templates, because of 3a.

## 4. Findings

### H3-1 — Medium — Verified — Server `new` silently loses extended alignment for `alignas(64)` types

* Evidence:
  * `memory_wrapper.hpp:68-76` declares only `operator new(size_t, const char*, int)` and `new[]`. There is no `std::align_val_t` form. Per C++17 [expr.new], a placement new of an over-aligned type first looks up `operator new(size, align_val_t, args...)` and then falls back to `operator new(size, args...)`. g++ gives no warning, even with `-Wall -Wextra -Waligned-new=all` (`$H3/exp/e8_overaligned_new.cpp`).
  * The front-end dumps show the difference. `$H3/exp/e8.server.original` contains `operator new (64, (const char *) "...", 4)`. `$H3/exp/e8.sa.original` contains `operator new (64, 64)`.
* Census: all 340 server TUs were run with `-fsyntax-only -include $H3/al/probe_aligned_new.hpp`. The probe declares the aligned placement forms `= delete`. **6 sites** were flagged (`$H3/al/*.out`):
  * `src/query/query_hash_join.c:3556` `new hjoin_build_lane[1] ()`
  * `:4632` `new hjoin_build_lane[want] ()`
  * `:6226` `new hjoin_probe_exch_lane[want] ()`. The types are `struct alignas (64)` at `:467` and `:494`.
  * `:11427-11428` `new parallel_query::thread_safe_queue<void *> (q_cap)`. Members are `alignas (64)`, `px_thread_safe_queue.hpp:37,74-78`.
  * `src/query/parallel/px_query_execute/px_query_executor.cpp:45` `new queue (estimated_jobs)`, the same queue type.
* Impact:
  * These objects get malloc's 16-byte alignment instead of 64. The false-sharing padding that motivated `alignas` (per-lane locks and atomics in parallel hash join) is defeated in the server, but kept in SA.
  * Formally this is UB. A build with alignment-assuming SIMD (`-mavx*`, AVX-512 aligned moves) could fault. Today there are no `-march` flags (`CMakeLists.txt` sets `-march` only for 32-bit builds at `:676-677`).
* Why it is C++-specific: `align_val_t` overload selection is C++17 behaviour. The macro converts ordinary `new` into a placement form that has no aligned overload.
* Fix: add `operator new(size_t, std::align_val_t, const char*, int)` and `new[]` overloads that call `cub_aligned_alloc` (`memory_cwrapper.h:216-217`). Better, drop the macro and record the call site some other way, e.g. `__builtin_return_address` in the replaced global `operator new`. Keep the probe header as a CI tripwire.

### H3-2 — Medium — Verified — `new` failure semantics differ by build mode

* Evidence:
  * The server form is declared `noexcept` (`memory_wrapper.hpp:68,73`), so a failed allocation makes the new-expression yield NULL without running the constructor.
  * SA, CS and ASan-server builds (`memory_wrapper.hpp:48-63` disables the macro under ASan) use the throwing global `operator new`. The replaced version throws `std::bad_alloc` (`memory_wrapper.cpp:44-95`).
  * The STL in the server also throws, because it uses the global form.
* Count (`$H3/new_sites_by_file.txt`): 201 rewritten new-expressions in 70 server source files. 56 of those files (157 sites) are also compiled in SA and/or CS, where the same text throws. Top files: `query_hash_join.c` 14, `db_json.cpp` 10, `page_buffer.c` 10, `log_manager.c` 9, `histogram_sampler_sr.cpp` 9.
* The code already works around this with dual idioms:
  * `lockfree_transaction_table.cpp:44-47`: "SERVER_MODE's new answers NULL (memory_wrapper.hpp); throw as SA_MODE's does".
  * `log_prior_inflight.cpp:165-167`.
  * `query_hash_join.c:3461-3474` uses `try { new } catch (bad_alloc) {}` plus an `if (== NULL)` check. 14 try blocks guarding a `new` were found next to catches of `bad_alloc`.
* Impact:
  * An OOM path that is tested in one mode is dead code in the other.
  * ASan server runs do not exercise the NULL-returning path that production uses.
  * A NULL check is missing wherever only `try`/`catch` was written, and vice versa. This is a heuristic, not enumerated. Cross-reference CBRD-29093.
* Fix: make the tracked form throwing (drop `noexcept`) to match the global form, or migrate to explicit `new (std::nothrow)` where NULL is wanted.

### H3-3 — Low — Verified (standard plus code; not run) — Server `new` leaks if the constructor throws

* Evidence:
  * No `operator delete (void*, const char*, int)` exists anywhere: `grep -rn "operator delete *(void *\*[a-z]*, *const char" src` returns nothing, and `memory_wrapper.cpp:173-240` has only the standard forms.
  * Per [expr.new], if a placement allocation has no matching placement deallocation function, the storage is not freed when the constructor throws.
  * Concrete instance: the constructor at `lockfree_transaction_table.cpp:37-48` throws `std::bad_alloc` when its inner `new descriptor[]` returns NULL in the server. Its caller `log_prior_inflight.cpp:172` `new lockfree::tran::table (...)` (that TU includes `memory_wrapper.hpp`, at `:50`) then leaks `sizeof (table)`.
  * Any constructor that throws (for example because an STL member's allocation throws) leaks in the same way, and only in the server.
* Why it is C++-specific: placement-delete matching only exists in C++.
* Fix: add `inline void operator delete (void *p, const char *, int) noexcept { cub_free (p); }` and the `[]` form. Better, remove the macro (see H3-1 and H3-2).

### H3-4 — Medium — Verified — `mprec.h` renames `std::ratio` (and has other generic object-like macros), depending on include order

* Evidence: `src/base/mprec.h:341-360` unconditionally defines `cmp`, `diff`, `mult`, `lshift`, `ulp`, `ratio`, `tens`, and others.
* Preprocessed `_Jv_` tokens outside mprec/dtoa:
  * SERVER `dtoa.c` and `mprec.c`: `ratio` -> `_Jv_ratio` 32 times inside libstdc++ `<ratio>` and 10 times inside `<chrono>`.
  * CS `object_domain.c`, `object_domain_convert.cpp` and `util_common.c` (cubridcs and cubridcs_mc): the same.
  * SA and SERVER `object_domain*.c`: not affected, because `<chrono>` was entered before `mprec.h`.
* Chains:
  * SERVER dtoa.c: `memory_wrapper.hpp > memory_cwrapper.h > memory_monitor_sr.hpp > tbb/concurrent_unordered_map.h > ... > _machine.h > <thread> > <chrono> > <ratio>`.
  * CS: `parser.h > parse_tree.h > string_opfunc.h > string_regex.hpp > re2/re2.h > <mutex> > <chrono> > <ratio>`.
* Impact:
  * In those objects, `std::chrono::duration<long, std::ratio<...>>` is a different type, `std::_Jv_ratio`, so it has different mangled names and typeinfo.
  * It links today. But any non-inline function that takes chrono types, declared in a header included after `mprec.h` and defined in another TU, would fail to link. Any use of `std::ratio` after `mprec.h` in those TUs would fail to compile.
  * Inline and template entities that mention chrono types differ between TUs (formal ODR violation).
  * Whether a TU is affected changes with unrelated include edits.
* Why it is C++-specific: C has no namespaced `ratio` template. The renames are harmless in the original C (classpath) code.
* Fix: move the renames into `mprec.c`/`dtoa.c` (the only definers), or `#undef` them at the end of every consumer, or include `mprec.h` last.

### H3-5 — Low — Verified — The malloc-family macros have no ordering rule, and 206 of 328 server TUs include library headers after them

* Evidence: sections 2d, 3a and 3b. The comments say `memory_cwrapper.h` can go "ANYWHERE" (`memory_cwrapper.h:33`, `memory_wrapper.hpp:43`), and `memory_alloc.h` and `dbtype.h` pull it in deep inside the include tree.
* Impact today: none. There are 0 expansions in libstdc++, third-party or libc code. The protection is circumstantial (see the three facts in 3a).
* Latent breakage, and in which builds:
  * Including `<ext/malloc_allocator.h>` is a compile error, today and with GCC 14.
  * Any third-party header that calls `std::free`/`std::malloc` would break, and only in server builds.
  * A header that calls an unqualified `free(p)` in inline code (for example a C library header with inline helpers) would be silently converted to `cub_free`. That stays harmless only while the magic check holds (H3-11).
* Fix: rename the wrappers so they need no macros (call `cub_alloc` explicitly, or use `-Wl,--wrap=malloc` or malloc hooks for tracking). At minimum, document `memory_cwrapper.h` as "after all system/third-party headers" and add a `-H` based CI check like the one in this report.

### H3-6 — Low — Verified — The `memory_wrapper.hpp`-last rule is fully complied with, but violations are only partly caught

* Evidence: section 2c gives 320 of 320 server TUs clean and 334 of 335 sources textually clean (lea_heap.c is exempt).
* The CI check is textual and per changed file (`check.yml:230-289`). It only covers files listed in `cubrid/CMakeLists.txt`.
* Experiment e1: a violation with `<sstream>` compiles and silently routes libstdc++'s `new __cache_type` (`locale_facets.tcc`) through the noexcept NULL-returning allocator.
* Fix: same as H3-1 and H3-2 (drop the keyword macro). Until then, add a `-H` check for "no header first entered after `memory_wrapper.hpp`".

### H3-7 — Low — Verified — Member names `malloc`/`free` need `#undef` workarounds

* Evidence: section 3c, `customheaps.cpp:27-32,144-145`.
* `customheaps.cpp:144-145` re-defines `malloc` and `free` to `cub_*` unconditionally, including in SA/CS builds where `cub_alloc` does not exist. It is harmless only because it is at end of file.
* All failure modes are compile-time, as e5 shows.
* Fix: rename the heaplayers methods, or wrap the calls as `(th->malloc) (sz)`.

### H3-8 — Low — Verified — TU-local `strlen` macro (44 files) leaks into header code

* Evidence (`$H3/strlen_macro_files.txt`): 6 files have `#include` lines after the define. Preprocessing shows that header code gets rewritten in:
  * SA `boot_cl.c` and `authenticate.c`: `object_representation.h:2301`.
  * SA/CS `db_macro.c`: `dbtype_function.i:1918,1956`.
* Both are `STATIC_INLINE` (`object_representation.h:1362`, `dbtype_function.i:119`), so there is no ODR issue.
* But `dbtype_function.i:1956` passes `strlen (str) + 1` to `er_set (... ER_OUT_OF_VIRTUAL_MEMORY ...)`, whose message is `%1$zu` (`msg/en_US.utf8/cubrid.msg:75`). In those TUs it becomes an `int`, while elsewhere it is a `size_t`: a varargs type mismatch, benign on x86-64 for small non-negative values.
* C++ aspect: the macro changes the deduced type for `auto` and templates (`size_t` to `int`). No such use was found.
* Fix: delete the 44 macros and use `CAST_STRLEN` (`porting.h:476`).

### H3-9 — Low — Verified — `#define bool char` in the public C header vs a C++-compiled library

* Evidence:
  * `src/compat/dbi_compat.h:30-32` has `#ifndef __cplusplus` / `#define bool char`.
  * The header is installed as `dbi.h` (`cubrid/CMakeLists.txt:837-841`).
  * Its prototypes take and return `bool`, e.g. `:155` `db_set_keep_session (const bool)`, defined in `db_admin.c:3640`, which is compiled as C++.
* Impact:
  * A C client that passes a non-0/1 `char` gives the C++ callee a `bool` with an invalid object representation (UB).
  * Under C23, `bool` is a keyword, so redefining it is ill-advised, and it collides with `<stdbool.h>`.
  * Size and ABI match on x86-64.
* Fix: in C, use `#include <stdbool.h>` (or `_Bool`).

### H3-10 — Low — Verified (demo) — SA/CS `pthread_mutex_*` stub macros could rewrite libstdc++'s gthread wrappers

* Evidence:
  * 21 sources define stubs such as `page_buffer.c:98-103` (`#if !defined(SERVER_MODE)`: `pthread_mutex_lock(a) 0`, `pthread_mutex_unlock(a)` empty).
  * libstdc++ 11 on this target uses non-weak gthreads (`gthr.h:140-141`), so `__gthrw_(pthread_mutex_lock)` expands to the bare name.
  * `$H3/exp/e10.i`: with `<pthread.h>` seen first, then the stubs, then a first `<mutex>`, the result is `__gthread_mutex_lock (...) { if (__gthread_active_p ()) return 0 ; ...}`.
  * Compilation still fails (`gthr-default.h:740,779: return-statement with no value`), but only because unlock and destroy expand to nothing. A stub set that expanded to `0` throughout would compile, and `std::mutex::lock()` would silently do nothing.
* Today: only `perf_monitor.c` includes headers after the stubs, and `gthr-default.h` is entered earlier there (`-H` lines 126/263 vs 861/351).
* Fix: replace the stubs with `static inline` no-op wrappers under a CUBRID-prefixed name.

### H3-11 — Low — Suspected (not C++-specific) — The tracked/untracked mix relies on a 4-byte tail magic

* Evidence: `memory_monitor_sr.hpp:268-297` decides by `metainfo->magic_number == m_magic_number`. `stat_id` is only checked by `assert` (`:283`), then used as an index in `s.stat_mem_usage[metainfo->stat_id] -= ...`.
* Untracked blocks still reach `cub_free`:
  * glibc `strndup` (`parser_support.c:12093`), `asprintf`/`vasprintf`, `open_memstream` (`porting.c:923-983,2067`)
  * monitor-internal `(malloc)` allocations (`memory_wrapper.cpp:54`)
  * blocks allocated before `mmon_initialize`
* If the user data in the last 16 bytes of such a block equals "MMON" at the magic slot, release builds write out of bounds.
* No concrete exploitable case was established. Noted here because question 3 asked about mixing.
* Fix: keep a side table, or verify `stat_id < MMON_MAP_RESERVE_SIZE` and `allocated_size == usable size` in release builds too.

### H3-12 — Info

* Inactive on Linux: section 1c.
* `likely`/`unlikely` are function-like and do not touch `[[likely]]`.
* `system.h` `MIN`/`MAX`/`DIM` are uppercase and safe.
* The two copies of the comment table contradict each other (section 2a).

## 5. Mode differences (question 4)

| Aspect | SERVER (non-ASan) | SERVER + ASan | SA / CS |
|---|---|---|---|
| `new T` in a .c/.cpp body | `operator new(size, file, line) noexcept` -> `cub_alloc`, NULL on OOM, no alignment (H3-1, H3-2) | throwing global `new` (macro off) | throwing global `new`, aligned overload for `alignas` types |
| ctor throws inside `new` | block leaked (H3-3) | freed | freed |
| `malloc`/`free` etc. in TU and header code after `memory_cwrapper.h` | `cub_*`, tracked by the memory monitor | same | plain libc |
| std headers pre-included by `memory_cwrapper.h` | 41 libstdc++ headers plus tbb (via `memory_monitor_sr.hpp`) | same | only `<stdlib.h>`, `<stdint.h>`, `<assert.h>` |
| `mprec.h` `ratio` hits libstdc++ | dtoa.c, mprec.c | same | CS: object_domain.c, object_domain_convert.cpp, util_common.c; SA: none |
| TU-local `pthread_mutex_*` stubs | not defined | not defined | defined in 21 files (H3-10) |
| `strlen` macro reaching header code | none found | none found | boot_cl.c, authenticate.c (SA), db_macro.c (SA/CS) |

Because of the pre-included header set, a server TU can compile while the same file fails in SA/CS for a missing `#include <vector>`. The reverse case is masked in server builds.

## 6. Commands (all read-only with respect to the repo)

```sh
H3=/home/vimkim/.local/state/c-as-cpp-survey/headers/H3
# 1. job generation: strip -c/-o/-MD/-MF/-MT/-MQ, add -E -H -o /dev/null; cwd = entry directory; CCACHE_DISABLE=1
python3 $H3/tools/mkjobs.py /home/vimkim/gh/cb/develop/build_preset_debug_gcc/compile_commands.json $H3/hh ALL   # 1533 jobs
ls $H3/hh/*.sh | xargs -P 32 -n 1 bash            # 14 s; all rc=0
python3 $H3/tools/analyze.py $H3/hh $H3/analysis.json
# 2. expansion census (server): same command with -E -o - piped into tools/count_expansions.py -> $H3/ee/*.json
ls $H3/ee/*.sh | xargs -P 32 -n 1 bash
# 3. over-aligned new probe (server): same command with -fsyntax-only -include $H3/al/probe_aligned_new.hpp -> $H3/al/*.out
ls $H3/al/*.sh | xargs -P 32 -n 1 bash             # 338 rc=0, 2 rc=1 (query_hash_join.c, px_query_executor.cpp)
# 4. experiments: $H3/exp/e*.cpp with $(cat $H3/srvflags.txt) -fsyntax-only ; e8 with -fdump-tree-original=<scratch file>
# 5. greps: $H3/grep_define_kw_all.txt, grep_undef.txt, grep_member_calls.txt, grep_free_as_value.txt, grep_bad_alloc.txt
#    lowercase header macro vs libstdc++/3rdparty identifier scan: $H3/lower_macro_collisions.txt
```

Helper scripts are in `$H3/tools/`: `mkjobs.py`, `analyze.py`, `count_expansions.py`, `ifstack.py`.

## 7. Limitations

* Only the `build_preset_debug_gcc` configuration on Linux, GCC 11 / libstdc++ 11, was measured. Release, ASan and clang configurations were not preprocessed. GCC 14 headers were grepped only.
* `-H` reports headers that are actually entered. A header skipped by its include guard after the macro point is correctly treated as not late. Headers with `#pragma once` behave the same way.
* "Late" in section 2d counts entry order, not whether the header's affected tokens come after the macro inside the same file. The project-header ODR check was therefore refined by hand (px_query_job.hpp).
* Nothing was linked or run (repo rules). The H3-1 misalignment, the H3-3 leak and the H3-11 OOB are established from the front-end output and the standard, not from runtime observation.
* The H3-2 dual-idiom audit, i.e. which `new` sites lack a NULL check or a catch, is heuristic and was not enumerated. That work belongs with CBRD-29093.
* The `pthread_mutex_*`, `strlen` and other TU-local macros were checked only where they precede `#include` lines. The same names inside later macro bodies of the same TU are intended.
