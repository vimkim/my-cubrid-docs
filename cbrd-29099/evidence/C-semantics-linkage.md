# C — Control flow, language semantics, linkage and lifetime (C code compiled as C++)

Repo: `/home/vimkim/gh/cb/develop` @ `ee957d8b63` (develop). Repo was read only. Build DB: `build_preset_debug_gcc/compile_commands.json`
(1545 entries: 947 `.c` via g++, 586 `.cpp` via g++, 12 `.c` via gcc). g++ 11.5.0, `-std=c++17`.
Scratch artifacts: `/home/vimkim/.local/state/c-as-cpp-survey/evidence/C-scratch/`.

Note on scope: C++ exceptions and `noexcept` are out of scope. Another team covers them. Where a fix could use an exception, the text says only "see exception team".

## 0. Quantitative summary

| Subtopic | Count / distribution | Risk headline |
|---|---|---|
| setjmp/longjmp sites (live code) | 9 setjmp sites in 8 files: parser `PT_SET_JMP_ENV` ×6 (compile.c 1, parse_tree_cl.c 3, view_transform.c 1, method_transform.c 1), optimizer 1 (query_graph.c:551), loaddb 1 (load_sa_loader.cpp:6943), csql 5 (csql.c ×2, csql_result.c, csql_session.c, csql_support.c), error_manager.c ×3, boot_sr.c 1. transform_cl.c:4951 is dead code (`ENABLE_UNUSED_FUNCTION`). No `sigsetjmp` | **loaddb**: longjmp crosses a C++ bison parser on the routine data-error path (C-1). **createdb Ctrl-C**: async longjmp crosses `scope_exit` and `unique_lock` (C-4). **parser OOM**: crosses `std::unordered_map`, `std::string`, `string_buffer` (C-5). optimizer and csql: clean (no C++ objects in their frames) |
| longjmp out of a signal handler | 4 handler families: `csql_pipe_handler` (3 files), `iq_pipe_handler`, `er_event_sigpipe_handler`, `boot_ctrl_c_in_init_server` | C-4, C-6, C-8 |
| Non-trivial objects passed through `...` | **0** `-Wconditionally-supported` varargs diagnostics over 1533 g++ TUs. 65 `va_start`, 2 `va_copy` | clean. Minor va_list misuse (C-13) |
| Strict aliasing | No `-fno-strict-aliasing` anywhere in CMake. Release is `-O2 -Wall -Werror` (implies `-Wstrict-aliasing=3` is clean). Level-2 scan: **172** warnings (111 "will break", 61 "might break") in 49 files (top: log_tran_table.c 15, expr_batch.c 14, btree.c 12, schema_template.c 12, schema_manager.c 12, unload_object.c 12). `OR_GET/PUT_INT/SHORT` `*(T*)char_buf` accessors: **514** uses (base 182, storage 142, query 96, object 61). Explicit `*(T*)&x` deref casts: 164 (storage 50, object 43) | Low in practice (C-10) |
| Unions | 103 union declarations (base 24, query 19, storage 14, parser 10). Union punning only in dtoa/mprec (`double_union`). 0 unions with a non-trivial member that lack a user-provided constructor | Low (C-11) |
| Static init / destruction | `libcubrid.so` (server): **204 TUs** have a dynamic initializer (**93 are `.c`**), with **288** `__cxa_atexit` destructor registrations. cs and sa build dirs (partial object sets): 49 TUs / 161 registrations and 57 TUs / 129 registrations. Namespace-scope class-type objects in `.c` files: 36 (grep) + 12 `LF_TRAN_SYSTEM` objects with a hidden C++ member | **exit() from a live multi-threaded process now runs destructors** (C-2, C-3). No concrete cross-TU SIOF found |
| thread_local with a non-trivial destructor in a `.c` file | 2 (tde.c:1231, query_dump.c:3298) | C-7 |
| C callbacks and linkage | qsort 69, bsearch 12, pthread_create 22, atexit 2, signal/sigaction registrations 217, dlsym/`utility_load_symbol` sites ~15. All dlsym targets are exported unmangled. JNI file and timezone lib are compiled as C | Low (C-16) |
| goto + RAII in `.c` | 2034 `.c` functions use `goto`. **28** of them also declare RAII objects (query 10, transaction 6, storage 3, connection 3, communication 2). Inspected 8, no defect found | Low (C-18) |
| VLAs | **23** declarations, all in `src/query/numeric_opfunc.c`, bounded (≤ ~1 KB per frame) | Low (C-15) |
| Other traps | compound literals 18 (system_parameter.c:6021-6038); GNU designated initializers (C++20) 1143 (system_parameter.c 1107); anonymous structs 2 (lock_manager.h:196,201); out-of-range enum casts 192 (`CHECK_CONNECT_ERROR`); `(char *)"literal"` casts 212 (broker 113); `register` 1 (dead code); `_Bool` 0; `restrict` 0 used as a keyword; `sizeof('c')` 0; `alloca` 0; flexible array members 0 pedantic hits; `__int128` ~60 pedantic hits | Low (C-12, C-14) |

## 1. Findings

### C-1 — High — Verified: loaddb SA `longjmp` crosses a C++ bison parser, and it does so on the ordinary data-error path

- setjmp: `src/loaddb/load_sa_loader.cpp:6943` `if (setjmp (ldr_Jmp_buf) != 0)`. Normal branch: `:6972` `ldr_Driver->parse (object_file);`
- longjmp sites: `:7174` (`ldr_abort`: `longjmp (*ldr_Jmp_buf_ptr, 1);`) and `:5052` (`check_commit`, when interrupted).
- `ldr_abort ()` is called from the per-row semantic actions: `:1032`, `:1044`, `:1069`, `:1081`, `:1091`, `:1310`, `:2082`, `:5208`, `:5288`. For example, in `sa_object_loader::process_line`, `:1027-1032`: `if (er_errid () != NO_ERROR) { display_error (0); ... ldr_abort (); return; }`.
- Frames that are skipped: `src/loaddb/load_driver.cpp:93-95` `parser parser (*this); return parser.parse ();`. The parser class is bison `lalr1.cc` (`load_grammar.yy:23` `%skeleton "lalr1.cc"`). Its member `stack_type yystack_` (`build_preset_debug_gcc/load_grammar.hpp:527`) is `stack<stack_symbol_type>`, and that wraps `std::vector` (`build_preset_debug_gcc/stack.hh:47` `template <class T, class S = std::vector<T> >`). The frames of the `sa_object_loader` member functions are skipped too.
- Why it matters: C++ makes this `longjmp` UB ([csetjmp.syn]/2: UB if replacing it with throw/catch would run any non-trivial destructor). It happens on every SA load that aborts on a bad row, not only out of memory. The visible result is that the parser stack's heap memory and the symbol values are never freed, and the scanner/driver state is left mid-parse.
- Fix: set an abort flag in `ldr_abort`/`check_commit` and return. Check the flag in the grammar actions and call `YYABORT`, so `parse ()` returns normally. Alternatively, throw and catch in `ldr_sa_load` (see exception team).

### C-2 — High — Verified mechanism, Suspected outcome: `exit()` from a server worker thread now runs C++ static destructors while daemons and workers keep running

- Server code calls `exit()` from arbitrary threads:
  - `src/transaction/log_page_buffer.c:12334` (`logpb_fatal_error_internal`, NDEBUG): `exit (EXIT_FAILURE);`
  - `src/base/error_manager.c:1928` (`ER_EXIT_DONT_ASK`): `er_final (ER_ALL_FINAL); exit (EXIT_FAILURE);`
  - `src/base/error_manager.c:1715` (`er_stop_on_error`)
  - `src/query/dblink_2pc_daemon.c:728`
- In the fatal-log path, the `atexit` shutdown hook is disabled first: `log_page_buffer.c:12320` `boot_donot_shutdown_server_at_exit ();`. Threads are not stopped. Worker threads are detached (`src/thread/thread_worker_pool_impl.hpp:1575-1576` `thread = std::thread (...); thread.detach ();`).
- `exit()` then runs the destructors registered by 204 server TUs (288 `__cxa_atexit` registrations; 93 of the TUs are `.c`). Examples taken from the objects' static-init relocations:
  - `src/storage/system_catalog.c:285` `static catalog_hashmap_type catalog_Hashmap;`. Same pattern in `slotted_page.c:161`, `serial.c:156`, `filter_pred_cache.c:83`. Their destructor reaches `lockfree::hashmap::~hashmap → destroy ()` (`src/base/lockfree_hashmap.hpp:232-263`), which runs `freelist_retire (...)`, `delete [] m_buckets; ... delete m_freelist;`.
  - `src/base/lock_free.c:48-59`: 12 `LF_TRAN_SYSTEM x = LF_TRAN_SYSTEM_INITIALIZER;` objects. They look like C aggregates (`lock_free.h:183-184` `{ NULL, 0, {}, 0, 0, 100, 0, NULL }`), but the `LF_BITMAP` member is `lockfree::bitmap`, whose destructor `~bitmap () { destroy (); }` (`src/base/lockfree_bitmap.cpp:47-50`) frees the bitfield.
  - `src/transaction/log_global.c:101-104` `log_global::~log_global () { delete writer_info; }` on `LOG_GLOBAL log_Gl;` (`:85`).
  - `lk_Gl` (`lk_global_data::~lk_global_data`), `vacuum_Data` (`vacuum_data::~vacuum_data`), `vacuum_Recovered_dropped_files` (`vacuum.c:597`), `xcache_Global`, `cdc_Gl`, `user_host_Map` (`host_lookup.c:113`, `std::unordered_map<std::string,int>`), `HEAP_SCANCACHE_BLOCK_ALLOCATOR` (`heap_file.c:1227`, holds `std::function`).
- Why it matters: when CUBRID was compiled as C, these globals had no destructors, so `exit()` from a fatal path only ran `atexit` hooks and flushed stdio. Now `exit()` frees lock-free hash buckets, bitmaps and log-writer state that other running threads still use (lookups, flush and vacuum daemons). The result can be a use-after-free, a crash during the "clean" fatal exit, or a hang. Normal shutdown avoids this because every hashmap is destroyed explicitly first (`system_catalog.c:2614,2648`, `slotted_page.c:1019`, `serial.c:3152`, `filter_pred_cache.c:232`, `xasl_cache.c:406,415,459`) and `cubthread::finalize ()` runs before `main` returns (`network_sr.c:1313`).
- Fix: in fatal paths, flush and then call `_exit()`/`quick_exit()` instead of `exit()`. Or make these globals trivially destructible: leaky singletons (`static T &g = *new T;`) or `constinit` POD plus an explicit `init`/`destroy`.

### C-3 — Medium — Verified mechanism, Suspected outcome: cub_master's SIGTERM/SIGINT handler calls `er_set` and `exit()`, and that runs a joining `std::unique_ptr` destructor inside the signal handler

- `src/executables/master.c:237-247` `css_master_cleanup (int sig)` contains `MASTER_ER_SET (...)` (a pthread lock plus `er_set` → `std::unique_lock er_Log_file_mutex`), then `exit (1);`. It is registered for SIGINT, SIGTERM and SIGABRT at `:279-289`. The normal shutdown path also calls it: `:1550` `css_master_cleanup (SIGINT);`.
- The global is `src/executables/master_server_monitor.cpp:34` `std::unique_ptr<server_monitor> master_Server_monitor`. Its destructor (`:53-57`) calls `stop_monitoring_thread ()`, which does `std::lock_guard<std::mutex> lock (m_server_monitor_mutex); ... m_monitoring_thread->join();` (`:66-75`). The monitor is created whenever `auto_restart_server` is set (`master.c:1536-1539`), and that parameter defaults to `true` (`system_parameter.c:2294-2300` `{.b = true}`).
- Hazards:
  - If the signal interrupts the main thread inside `produce_job` (which holds `m_server_monitor_mutex`) or inside `er_set`, the handler self-deadlocks and cub_master hangs on stop.
  - No thread blocks signals (no `pthread_sigmask` in master*). If the kernel delivers the signal to the monitor thread, `join()` on itself throws `std::system_error` inside a destructor, which ends in `std::terminate`.
  - Detached heartbeat threads (`master_heartbeat.c:5221`) keep running while the `libcubridcs` static destructors run.
- Fix: in the handler, only set a `volatile sig_atomic_t` flag (or write to a self-pipe), and do the cleanup and `exit` in the main loop. Join the monitor explicitly before `exit`.

### C-4 — Medium — Verified: Ctrl-C during createdb does an asynchronous `_longjmp` out of deep storage code, across C++ RAII

- `src/transaction/boot_sr.c:1318-1321` `boot_ctrl_c_in_init_server (...) { _longjmp (boot_Init_server_jmpbuf, 1); }`. It is installed at `:1792` (`os_set_signal_handler (SIGINT, ...)`); the setjmp is at `:1795`. The protected call is `boot_create_all_volumes (...)` (`:1800`), which formats volumes and fixes and logs pages.
- Example frames that can be active when SIGINT arrives:
  - `src/storage/page_buffer.c:7064` `scope_exit unlock_BCB ([bufptr] () { PGBUF_BCB_UNLOCK (bufptr); });` in `pgbuf_latch_bcb_upon_fix`, which runs on every page fix.
  - `src/base/error_manager.c:1622` `std::unique_lock<std::mutex> log_file_lock (er_Log_file_mutex);` in `er_set_internal`.
- After the jump, the landing code calls `boot_remove_all_volumes (...)` and `er_set (... ER_INTERRUPTED ...)` (`boot_sr.c:1883-1886`). If the jump skipped the `unique_lock` destructor, that `er_set` self-deadlocks. If it skipped the `scope_exit`, a BCB mutex stays locked.
- Why it matters: this is C++ UB (destructors skipped) on top of C async-signal UB. The Windows branch already uses the safe design (`:1323` `boot_Init_server_is_canceled = true;`).
- Fix: use the flag approach on all platforms and poll it at safe points.

### C-5 — Medium — Verified: parser out-of-memory `longjmp` crosses C++ locals

The jump buffer is set by `PT_SET_JMP_ENV` (`src/parser/parse_tree.h:92-107`) at `compile.c:391`, `parse_tree_cl.c:2149/2232/2293`, `view_transform.c:11210` and `method_transform.c:249`. The longjmp sites are `parse_tree.c:268` (node block `malloc` failure), `parse_tree.c:379` (string block) and `parse_tree_cl.c:574/588` (print buffer). Concrete chains:

- `pt_compile` (`compile.c:391`) → `pt_semantic_check` → `pt_resolve_names` (`semantic_check.c:14348`) → `pt_bind_spec_attrs` (`name_resolution.c:1160/1179`) → `pt_get_attr_list_of_derived_table` (`:13175`) → `pt_get_all_json_table_attributes_and_types`. That function has a live `std::unordered_map<size_t, PT_NODE *> sorted_attrs;` (`name_resolution.c:5195`) while it calls `pt_name (...)` (`:5205`) → `parser_new_node` → `parser_create_node` (`parse_tree.c:310`) → `parser_create_node_block` → `longjmp` (`:268`).
- `semantic_check.c:11619-11626` `std::string normalized_path; ... parser_alloc (parser, ...)`.
- Under `parser_parse_string` (`parse_tree_cl.c:2149`), the grammar action at `csql_grammar.y:7509` calls `pt_make_query_show_create_table`. That function holds `parser_block_allocator alloc (parser); string_buffer strbuf (alloc);` (`parser_support.c:8608-8609`) and then calls `parser_new_node` (`:8624`). `parser_block_allocator` holds two `std::function` objects built from `std::bind (&...::alloc, this, _1, _2)` (`parser_allocator.cpp:29-32`), which are heap-allocated, so the `longjmp` leaks them.
- `parse_tree_cl.c:2923-2924` (`pt_print_db_value`): `parser_block_allocator` plus `string_buffer`.
- `func_type.cpp:1292-1301`: `string_buffer expected_sb; string_buffer sgn_sb;` (default allocator, so `malloc`), then `pt_cat_error` → `pt_record_error` → `parser_new_node` (`parse_tree_cl.c:2362`). It is reached from `type_checking.c:13533` `func_type::Node funcNode (parser, node);`.
- Impact: UB, but only after `malloc` fails. The visible effect is leaked `std::function`, map nodes and `string_buffer` memory. Optimizer `longjmp` (`query_graph.c:551`, `qo_abort` `:7211`) was checked and is clean: no C++ objects in `src/optimizer/*.c` (grep returns 0).
- Aside, C-level and not specific to C++: the landing code calls `pt_record_error` (which allocates a node) **before** it clears `jmp_env_active` (`parse_tree.h:94-103`). Under persistent OOM it longjmps into itself again (loop). Nested `PT_SET_JMP_ENV` blocks (`pt_compile` → `mq_translate`) overwrite the shared `parser->jmp_env`, and the inner `PT_CLEAR_JMP_ENV` deactivates the outer one.
- Fix: turn OOM into a sticky error flag that is checked on return, or catch `std::bad_alloc` at the same boundaries (see exception team). At minimum, keep C++ objects out of the code that runs while a parser jump buffer is set.

### C-6 — Medium — Verified by code reading: `er_event` re-enters `er_set` while `er_Log_file_mutex` is held, so a non-recursive `std::mutex` self-deadlocks

- Chain:
  1. `src/base/error_manager.c:1622` takes `std::unique_lock<std::mutex> log_file_lock (er_Log_file_mutex);`.
  2. `:1627` calls `er_notify_event_on_error (err_id);` → `:1388` `er_event ();`.
  3. On a broken event pipe, `er_event` jumps from the SIGPIPE handler (`:446` `_longjmp (er_Event_jmp_buf, 1)`) to the landing code `:475-479` `er_set (ER_ERROR_SEVERITY, ..., ER_EV_BROKEN_PIPE, ...)`.
  4. That `er_set` reaches `er_set_internal`, which tries to lock `er_Log_file_mutex` again (`:1622`).
- The locking condition is always true with the default `er_log_level` = NOTIFICATION (`system_parameter.c:1151`). Locking a held `std::mutex` again is UB, and in practice it deadlocks.
- Also: `er_Event_jmp_buf` is a single process-global buffer (`:310`), and the SIGPIPE disposition is process-wide (`:468`, `:503`, `:576`). In multi-threaded cub_server, a concurrent `er_event` on another thread, or a SIGPIPE raised on another thread during that window, jumps to a buffer owned by a different thread.
- Trigger: `event_handler` is configured, the error id is in `event_activation`, and the handler process has died. This is rare, but the result is a server hang.
- Fix: in `er_event`, use `SIG_IGN` plus an `EPIPE` check, and report the broken pipe after the lock is released.

### C-7 — Low-Medium — Suspected: `thread_local` destructors in `.c` files race with process exit

- `src/storage/tde.c:1231` `thread_local tde_cipher_ctx_pool tde_Cipher_ctx_pool;`, with destructor `:1165-1172` → `EVP_CIPHER_CTX_free (m_ctx[i])`.
- `src/query/query_dump.c:3298` `static thread_local std::vector<const xasl_node *> qdump_Stats_hash_builds;`.
- Detached workers decrement `m_active_thread_count` as their last action (`thread_worker_pool_impl.hpp:1770-1790`, `on_thread_exit → fetch_sub`). The pool considers them gone at that point, but the thread-exit `thread_local` destructors run *after* it. They can therefore run concurrently with the main thread's `exit()`: static destructors and OpenSSL's atexit cleanup (`EVP_CIPHER_CTX_free` after `OPENSSL_cleanup`).
- Fix: free per-thread crypto contexts explicitly before the decrement, or join the workers.

### C-8 — Low — Verified: csql SIGPIPE longjmps cross only C frames. Two C-level notes

- Sites: `csql.c:441-443`, `csql_result.c:761-764`, `csql_session.c:743/789`, `csql_support.c:825-827`. The `csql_exit` longjmp is `csql.c:3283-3287` with setjmp at `:3306`. grep finds no C++ objects in `csql.c`, `csql_result.c` or `csql_support.c`. The only C++ locals in csql code are `csql_session.c:411/429` and `csql_result_format.c:1940`, and neither is on a jump path.
- Note 1 (Suspected): while `csql_pipe_handler` is installed around `db_query_*_tuple` (`csql_result.c:764` to `:994`), the client's `writev` (`connection_support.cpp:1042`, which cannot take `MSG_NOSIGNAL`) can raise SIGPIPE inside C++ network frames. Example: `network_cl.c:3832` takes a `std::lock_guard`, although that one is not on the fetch path.
- Note 2 (C-level): `os_set_signal_handler` sets no `SA_NODEFER` (`porting.c:1343-1365`), and glibc `setjmp` does not save the signal mask. After the first `longjmp`, SIGPIPE therefore stays blocked for the rest of the process.

### C-9 — Low — Verified: `loaddb` / `util_arm_signal_handlers` and other handlers call code that is not async-signal-safe

- `load_sa_loader.cpp:7338-7341` `ldr_signal_handler` calls `print_log_msg (...)` → `vprintf/vfprintf/fflush` (`load_db.c:104-122`).
- `server.c:208-220` `crash_handler` calls `er_print_crash_callstack`. This is an accepted crash-path practice.
- `server.c:226-265` `abort_handler` (debug builds) calls `logtb_collect_local_clients` (`malloc`) and `free`.
- `master.c:237` (see C-3).
- These are not specific to C++, except where the handler reaches `er_set`'s `std::unique_lock` (C-3, C-6).

### C-10 — Low — Verified warnings, miscompile not reproduced: strict aliasing is on in release builds

- No `-fno-strict-aliasing` in any CMake file. Release flags are `-O2` (`CMakeLists.txt:244-246`) plus `-Wall -Werror` (`:643-644`).
- Level-2 scan: 172 warnings. Highest-signal pattern: `OR_GET_BIGINT (datap, &num_keys)` with `long long num_nulls ..., num_keys` (`btree.c:23093`, `:23104-23110`; also `log_tran_table.c:4331-4335`, `:4485-4489`, `:6311-6331`). The macro writes through `INT64 *` (`object_representation.h:178-195`), and `INT64` is `int64_t`, which is `long`. GCC treats `long` and `long long` as different alias sets.
- Other patterns: `(int *) &enum_var` with `or_unpack_int` (`network_interface_sr.cpp:4703-4708`, `stream_to_xasl.c:3592`); `(MOBJ *) &class_ptr` (`unload_object.c` ×7); `WS_LIST_APPEND (&list, ...)` casts (`schema_manager.c`, `schema_template.c`).
- A standalone reproduction of the BIGINT and enum patterns (scratch `alias_test.cpp`, `enum_alias.cpp`) compiles correctly with g++ 11 `-O2`.
- The 514 `OR_GET/PUT_INT/SHORT` `*(int *)(char *)p` accesses on page and network buffers are latent. They are UB for declared `char[]` storage.
- Fix: memcpy-based accessors, or add `-fno-strict-aliasing` as a safety net.

### C-11 — Low — Verified: unions

- `mprec.h:104-115` `union double_union { double d; uint32_t i[2]; }; #define word0(x) (x.i[1])`. The comment there says the union was added "to avoid undefined behavior according to the ANSI C spec". Reading the inactive member is defined in C but UB in ISO C++; GCC documents it as supported.
- `Storeinc` (`mprec.h:121-127`) stores `ULong` data through `unsigned short *`, which violates aliasing in both languages.
- No union has a non-trivial member without a user-provided constructor (`heap_oos_value_ref.hpp:56-60` defines `value () : disk {} {}`).
- The DB_DATA, XASL, regu and parse-tree unions only hold POD members.
- Float/double serialization is clean: `byte_order.c:77-196` uses `char *` byte copies.

### C-12 — Low — Verified: out-of-range enum conversion (UB in C++17)

- `src/compat/db.h:93-94` `#define CHECK_CONNECT_ERROR() CHECK_CONNECT_AND_RETURN_EXPR((DB_TYPE) ER_OBJ_NO_CONNECT)`, where `ER_OBJ_NO_CONNECT` is `-224` (`error_code.h:297`).
- `DB_TYPE` has no fixed underlying type and its enumerators are non-negative (`dbtype_def.h:752-809`), so its range is about 0..63. g++ reports: `db.h:88: overflow in conversion from 'DB_TYPE' to 'int' changes value from '(DB_TYPE)4294967072' to '-224'`.
- 192 uses (db_obj.c 43, db_temp.c 38, db_admin.c 38, db_class.c 30, db_set.c 24).
- GCC does not exploit this without `-fstrict-enums`, which is not set.
- Fix: `CHECK_CONNECT_AND_RETURN_EXPR (ER_OBJ_NO_CONNECT)`.

### C-13 — Low — Verified: va_list handling

- `error_manager.c:1543` copies a va_list with `memcpy (&ap, ap_ptr, sizeof (ap));` instead of `va_copy`. This works on x86-64 SysV but is not portable.
- `log_page_buffer.c:12243` consumes `ap` with `vsnprintf`, and `:12294` (CUBRID_DEBUG only) consumes the same `ap` again with `vfprintf`. That is UB.
- No non-trivially-copyable object is passed through `...` anywhere: 0 diagnostics.

### C-14 — Low — Verified: compound literals at namespace scope

- `system_parameter.c:6007-6039` `static const int *PARAM_VALUE_SHARE[] = { (int[]) {2, PRM_ID_SR_NBUFFERS, PRM_ID_SORT_BUFFER_SIZE}, ... }` (18 entries).
- In C these literals have static storage. In GNU C++ a compound literal is a temporary; G++ (and Clang) give namespace-scope array literals static storage only as a documented optimization, which the GCC manual advises against relying on.
- Verified with scratch `cl_test.cpp`: g++ and clang++ both emit static `._anon_N` arrays.
- Fix: named `static const int` arrays.

### C-15 — Low — Verified: VLAs

- 23 declarations, all in `src/query/numeric_opfunc.c`: `:2145`, `:2148`, `:2253-2254`, `:2857-2859`, `:3135-3137`, `:3373-3375`, `:3570-3573`, `:5163-5166`.
- Sizes come from `_gv_numeric_precision_to_bytes_lookup[513]` (`:154`), so each array is at most about 30 `uint64_t`, and at most 4 arrays share a frame (about 1 KB). This is no stack risk in server threads. The CMake comment (`CMakeLists.txt:648-652`) marks the VLAs as deliberate.

### C-16 — Low — Verified: language linkage, dlsym and JNI

- Every name resolved with dlsym is exported unmangled. `nm -D` on `libcubridsa`/`libcubridcs` shows `T` for `csql`, `csql_get_message`, `utility_get_generic_message`, `utility_initialize`, `util_admin_usage`, `util_admin_version`, `createdb`, `loaddb_user`, `unloaddb`, `checkdb`, `backupdb`, `restoredb` and `statdump`.
- The exceptions are `estimatedb_data`/`edtimatedb_index` (`util_admin.c:1065-1066`). Their definitions are under `ENABLE_UNUSED_FUNCTION` (`util_sa.c:2275-2295`), and `"edtimatedb_index"` is a typo. Running these subcommands fails at dlsym, which has nothing to do with linkage.
- JNI: `cm_broker_jni.c` and `timezones/tzlib/timezones.c` are compiled by gcc as C. That avoids both name mangling and C++'s internal linkage for `const` objects at namespace scope, which `dlsym ("tz_country_count")` would otherwise not find.
- `JNI_CreateJavaVM` is taken through dlsym (`pl_sr_jvm.cpp:350/366`).
- 14 function↔object pointer casts are `-Wconditionally-supported` (dlsym results; fine on POSIX).
- C callbacks taking C++-linkage functions (qsort 69, bsearch 12, pthread_create 22, atexit 2, about 217 signal registrations): GCC ignores language linkage in function types, so this is Low.
- Aside: `atexit (boot_shutdown_server_at_exit)` (`boot_sr.c:244`) is registered after static initialization, so it runs before the static destructors. That ordering is correct.

### C-17 — Info — Verified: header inline variable with dynamic initialization emitted in every including TU

- `src/connection/connection_statistics.hpp:92` `inline std::pair<std::string, std::string> worker_to_string[...] = ...`. A guarded initializer appears in the static-init function of every server TU that includes the header (for example `lock_manager.c.o` and `vacuum.c.o`).
- No SIOF, because the guard is shared. It adds about one guard per TU and a destructor at exit (it would be part of C-2 if read during exit).
- `cubbase::count_registry` (`src/base/count_registry.hpp`) links static instances across TUs through `inline static count_registry *m_head = nullptr` (constant-initialized, so SIOF-safe). Its destructor does not unlink; `total ()` is only called at boot (`thread_manager.cpp:270`). Low.

### C-18 — Low — Verified: goto mixed with RAII

28 of the 2034 `.c` functions that use `goto` also declare RAII objects. I inspected `er_set_internal`, `qexec_execute_query` (`query_executor.c:28368-28369` two `scope_exit` plus `query_error:`/`end:` labels), `hjoin_p2_drain_stage` (`query_hash_join.c:10442` block-scoped `lock_guard`), `locator_insert_force` (`locator_sr.c:6956` `std::optional<heap_pending_record>`), `net_client_init`, `logtb_descriptors_start_scan` and two `db_string_regexp_*` functions. None has a double release or a manual unlock that conflicts with RAII. The C++ rule that forbids jumping over an initialization makes authors declare objects at the top or inside a block, and that works as a safety net. Full list: `C-scratch/goto_raii.txt`.

## 2. Exact commands run (all read only; outputs under C-scratch)

```
cd /home/vimkim/gh/cb/develop
grep -rnE '\b(sig)?setjmp\b|\b_setjmp\b|\b(sig)?longjmp\b|\b_longjmp\b|jmp_buf' --include='*.c' --include='*.cpp' --include='*.h' --include='*.hpp' --include='*.y' --include='*.l' src | grep -v '^src/heaplayers'   > C-scratch/setjmp.txt   (94 lines)
grep -rn 'PT_SET_JMP_ENV\|PT_CLEAR_JMP_ENV' src ... ; sed -n ranges of each site and callee
grep -nE 'std::(string|vector|map|unordered_map|...)|scope_exit|string_buffer|...' src/parser/*.c src/parser/*.y src/optimizer/*.c src/executables/csql*.c
# full-tree diagnostics pass (one g++ per TU from compile_commands.json, -o/-MD/-MF/-MT/-c removed):
python3 C-scratch/mkcmds.py -O2 -Wpedantic -Wconditionally-supported -Wvla -Wstrict-aliasing=2 -Wcast-function-type -Wno-error
  # each command: <g++ args> -fsyntax-only -fdiagnostics-color=never -fno-diagnostics-show-caret <flags> <file> >/dev/null 2>C-scratch/diag/NNNN.txt
tr '\n' '\0' < C-scratch/cmds.sh | xargs -0 -P 24 -n 1 bash -c        (1533 TUs, 1m21s)
cat C-scratch/diag/*.txt | grep -E ': (warning|error):' | sed -E 's/^([^:]+):([0-9]+):([0-9]+): /\1:\2: /' | sort -u > C-scratch/diag_uniq.txt   (2518 unique, 0 errors)
grep 'strict-aliasing' diag_uniq.txt > strict_alias.txt   (172)
# static init / destruction
nm -C build_preset_debug_gcc/cubrid/libcubrid.so | grep '_GLOBAL__sub_I_'          (216 incl. 7 libstdc++ .cc)
python3 C-scratch/sinit.py {cubrid,sa,cs}   # objdump -dr -C on each *.o, collect relocations in __static_initialization_and_destruction_0/_GLOBAL__sub_I_*, count __cxa_atexit and dtor symbols
objdump -dr -C --no-show-raw-insn .../lock_manager.c.o, .../vacuum.c.o   (manual inspection)
grep -nE '^(static |extern |const |inline |thread_local )*(const )?(std::...|cubthread::...|..._hashmap_type)...' src -r --include='*.c'  > C-scratch/globals_c.txt (36)
grep -rnE '\bthread_local\b|__thread\b' src ...
grep -rnE '\.detach \(\)|pthread_detach|PTHREAD_CREATE_DETACHED' src ...
grep -rnE '(^|[^A-Za-z0-9_>.])exit \(' src/base src/storage src/transaction src/query src/thread src/connection src/communication ...
# linkage
grep -rnE '\bdlsym\s*\(|GetProcAddress|utility_load_symbol' src ...
nm -D --defined-only build_preset_debug_gcc/{sa/libcubridsa.so,cs/libcubridcs.so} | awk '$3==sym'
nm -D --defined-only build_preset_debug_gcc/timezones/libcubrid_timezones.so
nm -C build_preset_debug_gcc/bin/cub_master | grep _GLOBAL__sub_I_ ; ldd build_preset_debug_gcc/bin/cub_master
python3 (compile_commands) -> list of the 12 TUs compiled by gcc
# counts
grep -rnE '\b(qsort|bsearch|pthread_create|atexit|pthread_key_create|pthread_once)\s*\(' / '(os_set_signal_handler|signal|sigaction)\s*\(' src --include='*.c' --include='*.cpp'
grep -rnoE '\bOR_(GET|PUT)_(INT|SHORT)\b' src ... (514)
grep -rnE '^\s*(typedef\s+)?union\b' src ... > unions.txt (103)
python3 C-scratch/goto_raii.py > C-scratch/goto_raii.txt
python3 (va_list reuse heuristic)
# standalone semantics checks (scratch dir only, not the repo):
g++ -std=c++17 -O2 [-fno-strict-aliasing] -S alias_test.cpp ; g++ -std=c++17 -O2 -Wstrict-aliasing=2 -S enum_alias.cpp
g++ -std=c++17 -O2 -S cl_test.cpp ; clang++ -std=c++17 -O2 -S cl_test.cpp
```
