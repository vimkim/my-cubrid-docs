# Findings — group E-boundaries (cross-cutting exception boundaries for src/storage)

Repo: /home/vimkim/gh/cb/develop @ ee957d8b63 (read-only). All line numbers refer to that tree.

---

## Q1. Where does an uncaught exception on a server/SA thread end up?

### 1.1 No safety net exists
- `grep -rn "set_terminate|set_new_handler|set_unexpected" src/` returns **nothing**. The only related call is
  `std::get_new_handler ()` in the replaced global `operator new` (src/base/memory_wrapper.cpp:77-86), which loops on a
  handler that is never installed and then `throw std::bad_alloc ()` (memory_wrapper.cpp:83).
- There is **no top-level `catch (...)`** anywhere on a request, worker, daemon, boot or utility-main path. The only
  `catch (...)` sites outside storage are: memory_wrapper.cpp:110,123,149,162 (nothrow `operator new` variants),
  src/loaddb/load_db.c:298 (`std::stoi` fallback) and src/transaction/log_manager.c:14181 (cleanup + `throw;`).

### 1.2 Server worker thread (request path) — call chain, none of it catches
| frame | file:line | catch? |
|---|---|---|
| `std::thread (&worker_impl::run_in_thread, this)` (thread entry) | src/thread/thread_worker_pool_impl.hpp:1575 | only `std::system_error` from the *constructor* (1578), not from the thread body |
| `worker_impl::run_in_thread` | thread_worker_pool_impl.hpp:1768-1775 | no |
| `worker_impl::run` loop | thread_worker_pool_impl.hpp:1733-1763 | no |
| `worker_impl::execute_current_task` → `m_wrapped_task->execute` | thread_worker_pool_impl.hpp:1853-1862 | no |
| `wrapped_task::execute` → `m_inner.task->execute` | thread_worker_pool_impl.hpp:2105-2109 | no |
| `css_server_task::execute` / `css_server_external_task::execute` | src/connection/server_support.c:2293 / 2311 | no |
| `css_run_one_request` → `css_internal_request_handler` | server_support.c:2345-2369, 531-568 | no |
| `net_server_request` → `(*func) (thread_p, rid, buffer, size)` | src/communication/network_sr.c:901, 1028 | no |
| `s*` handler → `x*` → storage | src/communication/network_interface_sr.cpp | no |

Note the resources that an unwind through `net_server_request` would skip even if somebody *did* catch above it:
`thread_p->pop_resource_tracks ()` (network_sr.c:1030), the defensive `pgbuf_unfix_all (thread_p)` (1033),
`logtb_exec_end` (1043), `release_packet` (1047), `db_clear_private_heap` (1051); and in
`css_internal_request_handler`, `lock_deferred_wake_on_request_end` and restoring the thread's tran index
(server_support.c:570-573).

### 1.3 Daemon threads
`daemon::daemon` starts `std::thread (daemon::loop_with_context, ...)` (src/thread/thread_daemon.cpp:62, 72).
`loop_with_context` (thread_daemon.cpp:209-244) and `loop_without_context` (248-273) call `exec_arg->execute (context)`
in a `while` loop with **no try/catch**. This covers every storage daemon: pgbuf maintenance/flush/post-flush/
flush-control (src/storage/page_buffer.c:18554-18620), DWB flush/sync (src/storage/double_write_buffer.cpp:4106, 4120),
heap bestspace (src/storage/heap_file.c:24978), vacuum master, log flush, checkpoint, and so on.

### 1.4 Boot / SA utility mains
- Server `main` (src/executables/server.c:276-334) → `net_server_start` → `boot_restart_server` (boot_sr.c). There is
  no try/catch in `server.c` or in `src/transaction/boot_sr.c` (grep: 0 `catch`). On Windows only there is an SEH
  `__try/__except (CreateMiniDump)` around the main thread body (server.c:284, 330). It does not cover worker threads.
- SA utilities: `cubrid` admin `main` (src/executables/util_admin.c:1176) `dlopen`s libcubridsa and calls the utility
  function directly: `status = (*loaded_function) (&util_func_arg);` (util_admin.c:1229). That covers `createdb`
  (util_sa.c:443), `restoredb` (util_sa.c:1075), `loaddb_dba/_user` (src/loaddb/load_db.c:953/966) and `unloaddb`
  (unloaddb.c:106). None of them has a top-level catch. In src/executables the only catches are 4
  `fs::filesystem_error` catches in loadjava.cpp. util_admin.c is compiled as C++ (util/CMakeLists.txt:203-210), so
  the exception can propagate, but nothing catches it.
- In SA mode the `memory_wrapper.hpp` `new` macro is **not** active, so `new T` throws there as well as STL growth.

### 1.5 What the process does
1. The exception leaves a `std::thread` body or `main`. The C++ standard says `std::terminate` is called. With
   GCC/libgcc, no handler is found during phase-1 search, so `__cxa_throw` calls terminate **without unwinding**.
   The core still shows the throw site, but no C++ destructor runs. (If a `noexcept` frame lies between the throw and
   the thread entry, the frames below it are unwound first and then terminate is called.)
2. The default handler is libstdc++'s `__gnu_cxx::__verbose_terminate_handler`, because no `set_terminate` exists.
   It prints `terminate called after throwing an instance of 'std::bad_alloc'` to **stderr**, which is not the CUBRID
   error log, and then calls `abort ()`.
3. `SIGABRT` → server signal handler:
   - Release builds: `crash_handler` (server.c:208-221) is registered for SIGABRT (server.c:289). It resets the
     signal to SIG_DFL and calls `er_print_crash_callstack` (src/base/error_manager.c:3930). That writes
     `$CUBRID/log/coredump/<proc>_<timestamp>.coredump` with the call stack. After the handler returns, glibc's
     `abort` raises SIGABRT again with the default action, which gives a **core dump**.
   - Debug builds: `abort_handler` (server.c:226-265, registered at 287) also sends `SIGABRT` to every *local client
     process* (`logtb_collect_local_clients`, then `kill (client_pid, SIGABRT)` at server.c:254). It then prints the
     call stack and calls `abort ()`.
4. `cub_master` restarts the server when `auto_restart_server` is set (default **true**: system_parameter.c:2294-2300;
   master.c:1530). The restarted server runs crash recovery.
5. SA utilities have no SIGABRT handler (no `SIGABRT` registration in util_admin.c or util_sa.c), so the process
   aborts with a core. The volumes are recovered at the next restart.

**Net:** today, a `bad_alloc` that escapes storage is a **server crash plus restart recovery**. It is never a statement
error. Diagnostics are poor: the exception type goes only to stderr, and `.coredump` has the stack but no type.

---

## Q2. Engine-wide exception idioms (src/ excluding src/storage)

### 2.1 Counts per top-level directory (code lines; comment-only lines excluded)
| dir | `catch (` | `noexcept` | `throw` (excluding `throw;`-only cleanup) |
|---|---|---|---|
| query | 39 | 21 | 2 (regex_error) |
| base | 11 | 66 | 4 (`bad_alloc` ×2, `bad_block_alloc`, `runtime_error`) |
| optimizer | 10 | 8 | 0 |
| transaction | 8 | 0 | 1 (`throw;` rethrow, log_manager.c:14185) |
| executables | 4 | 0 | 0 |
| loaddb | 3 | 8 | 0 |
| compat | 3 | 0 | 0 |
| thread | 1 | 0 | 0 |
| object | 1 | 0 | 3 (`throw er_errid ()` / `throw error` – int) |
| broker | 1 | 0 | 0 |
| connection | 0 | 104 | 0 |
| communication | 0 | 61 | 0 |
| **total** | **81** | **268** | — |

(For reference, src/storage has 32 `catch (` and 53 `noexcept` lines by raw grep.)

By exception type caught (outside storage): `std::bad_alloc` 56; `std::regex_error` 7 (string_regex_std.cpp);
`std::exception` 4 (memoize.cpp:859,893; px_query_checker.cpp:793; locale_helper.cpp:54); `catch (...)` 6;
`fs::filesystem_error` 4; `std::range_error` 2; `std::system_error` 1; `int &` 1 (schema_class_truncator.cpp:184).

Where `noexcept` appears: (a) `[...]() noexcept` deleter lambdas for asynchronous reply buffers in
network_interface_sr.cpp (61 lines); (b) socket/epoll/buffer classes in src/connection (master_connector, buffer,
controller) and src/base (epoll, nonblocking, span, byte_span_writer, DMRB); (c) the nothrow `operator new` variants and
the `memory_wrapper.hpp` `new(file,line)` (memory_wrapper.hpp:68,73); (d) conditional `noexcept` in `scope_exit`
(src/base/scope_exit.hpp: ctor/move ctor/dtor are `noexcept (noexcept (f_()))`-style).

### 2.2 Established patterns
1. **Narrow site catch, translated to an error code** (dominant; e.g. 27 sites in query_hash_join.c). One STL call
   sits inside `/* *INDENT-OFF* */ try { ... } catch (const std::bad_alloc &) { er_set (ER_ERROR_SEVERITY, ARG_FILE_LINE,
   ER_OUT_OF_VIRTUAL_MEMORY, 1, size); return ER_OUT_OF_VIRTUAL_MEMORY; } /* *INDENT-ON* */`. Examples:
   - src/query/query_hash_join.c:1880-1888 (`dst->segs.push_back`)
   - src/query/serial.c:3628-3636 (`tdes->m_written_serials.push_back`)
   - src/transaction/locator_sr.c:17377-17385 (`thread_p->oos_oids.push_back`)
   - src/transaction/log_manager.c:11685-11694 and 14090-14097 (`cdc_Gl.producer.dml_pending_lsa.emplace`)
2. **Wider "module boundary" catch** around a C++ island:
   - src/transaction/log_manager.c:~14470-14524: the CDC OOS expansion lambda block catches `bad_alloc` once.
   - src/storage/heap_file.c:16268-16280: catches `cubmem::bad_block_alloc` (using `e.requested ()`) and then
     `std::bad_alloc`. src/AGENTS.md:51 cites heap_file.c as the model.
   - src/optimizer/histogram/histogram_sampler_sr.cpp:1206-1225: `new col_collector_t<...>` inside try. The
     catch returns NULL, and the comment says this stops "the exception [from terminating] the server".
3. **Normalize the mode-dependent `new` to one behaviour** (SERVER noexcept-NULL vs SA throw):
   - To NULL: src/base/mem_block.cpp:36-52 (`new char[]` in try → NULL → `throw bad_block_alloc`);
     src/transaction/log_prior_inflight.cpp:164-178 (comment explains SA vs SERVER).
   - To throw: src/base/lockfree_transaction_table.cpp:44-47 (`if (m_all == NULL) throw std::bad_alloc ();` "throw as
     SA_MODE's does, for callers catching it").
   - Init boundary: src/base/lockfree_hashmap.hpp:270-291 (`hashmap::init` catches `bad_alloc` from
     `new freelist_type` and returns `ER_OUT_OF_VIRTUAL_MEMORY`. The comment says an escape "would unwind through C
     callers - xcache_initialize (), spage_boot (), catalog_initialize () - and end in std::terminate").
4. **`new (std::nothrow)` in headers or in TUs without the macro**: src/base/lockfree_freelist.hpp:207 (with a
   rationale: a throw "would unwind through a started lock-free transaction that nothing ends"),
   lockfree_hashmap.hpp:299-300, memory_monitor_api.cpp:46. The storage counterpart is bestspace_map.cpp:54-70:
   "the engine does not use exceptions, and in SERVER_MODE memory_wrapper.hpp turns 'new' into a macro that does not
   take std::nothrow". It uses `malloc` + `placement_new` (memory_wrapper.hpp:28-32).
5. **Swallow (best effort)**: src/query/vacuum_oos.cpp:235-243 (losing a skip hint is fine);
   src/base/stack_dump.c:606-618; src/base/memory_monitor_sr.hpp:312-322 (stat not recorded);
   src/query/query_executor.c:1770-1778 (returns `false`).
6. **Cleanup and rethrow**: src/transaction/log_manager.c:14176-14186 (`catch (...) { log_zip_free (unzip); throw; }`
   "the caller turns the exception into an error").
7. **Broad `catch (const std::exception &)` → result code**: src/query/memoize.cpp:859, 893 (also swallows
   `length_error` and similar).
8. **Non-allocation exceptions**: `std::regex_error` → `ER_REGEX_COMPILE_ERROR` (src/query/string_regex_std.cpp:126-131
   and 6 more). These catch only `regex_error`; `bad_alloc` from `std::wstring` or `std::locale` there is not
   caught. `std::stoi` uses `catch (...)` (load_db.c:296-301).
9. **Exceptions used as control flow**: src/object/schema_class_truncator.cpp:184, 295-311 throw and catch `int`
   error codes (client side).

### 2.3 Helpers
- **No generic "try-convert" helper or macro exists.** `grep -E "define \w*(TRY|CATCH|BAD_ALLOC|NOTHROW)"` finds no
  matches. Every site writes its own try/catch.
- `scope_exit` (src/base/scope_exit.hpp): RAII guard, conditional-noexcept dtor. Used in 1 file in base, 4 in
  query, 3 in storage (oos_file.cpp:928,1323,1767,2169), and 1 in transaction.
- `cubmem::extensible_block`, `extensible_stack_block<S>`, `appendable_array` (src/base/mem_block.hpp,
  extensible_array.hpp): exception class `cubmem::bad_block_alloc : std::bad_alloc` with `requested ()`
  (mem_block.hpp:124-141).
- `cubmem::private_allocator<T>` (STL allocator on the private heap), `private_unique_ptr<T>`, and
  `PRIVATE_BLOCK_ALLOCATOR` (src/base/memory_private_allocator.hpp:94, 151-173). These **do not throw**. See Q3.
- `std::unique_lock` / `std::lock_guard` are common (4 storage files, 19 query, 8 thread). They are the only RAII
  that reliably releases a lock while an exception unwinds.

---

## Q3. Other-module C++ APIs called from src/storage: throw or error code?

| API | throws? | evidence | notes for storage |
|---|---|---|---|
| `cubmem::extensible_block` / `extensible_stack_block` / `appendable_array` / `appendible_block` with the **default** `STANDARD_BLOCK_ALLOCATOR` or `EXPONENTIAL_STANDARD_BLOCK_ALLOCATOR` | **THROWS `cubmem::bad_block_alloc`** (an `std::bad_alloc`) in **all modes** | mem_block.cpp:36-52 (`new_chars`), 56-77, 90-117; default ctor uses STANDARD (mem_block.hpp:347-348); `extend_by/extend_to` (mem_block.hpp:395-408); extensible_array.hpp:146-148, 174-183 | strong guarantee: the block is unchanged on throw. Catch at the boundary, or pre-extend before a fix. |
| same with `PRIVATE_BLOCK_ALLOCATOR` | **no throw, silent failure** | memory_private_allocator.cpp:34-61: first alloc sets `b.dim = size` even when `db_private_alloc` returned NULL; on realloc failure it only `assert (false)` and keeps the old dim | the caller then `memcpy`s into NULL or a short buffer → SEGV or overflow. Not catchable. Needs a NULL/size check after `extend_to`. |
| same with `CSTYLE_BLOCK_ALLOCATOR` | no throw | mem_block.cpp:121-136: `b.ptr = realloc (b.ptr, size)` loses the old pointer on failure; only `assert` | leak plus NULL. |
| `cubmem::private_allocator<T>` (STL containers on the private heap) | **no throw: returns NULL from `allocate`** | memory_private_allocator.hpp:225-228 → `db_private_alloc` | STL assumes `allocate` never returns NULL, so the result is a NULL dereference, not an exception. |
| `cubpacking::packer` / `unpacker` | range errors → `er_set (ER_INTERFACE_NOT_ENOUGH_DATA_SIZE)` + sticky `m_error_code` (packer.cpp:46-50, 118-123), **no throw**. But it **throws** `bad_alloc` / `bad_block_alloc` / `length_error` from `set_buffer_and_pack_all` / `append_to_buffer_and_pack_all` (`eb.extend_to/extend_by`, packer.hpp:399-433), `unpack_string_to_memblock` (packer.cpp:759-775), `unpack_string` / `unpack_large_string` (`std::string` ctor, packer.cpp:581, 647), and `unpack_overloaded (std::vector<T>&)` (`container.resize (count)` with a count read from the buffer, packer.hpp:446-457) | | a corrupted or hostile count → `length_error`/`bad_alloc` (R4). In `unpack_string_to_memblock`, `len` stays uninitialized when the range check fails (packer.cpp:761-765). Storage user: src/storage/record_descriptor.cpp/.hpp. |
| `lockfree::hashmap` (src/base/lockfree_hashmap.hpp) and `lockfree::freelist` | **converted**: `init` catches `bad_alloc` → `ER_OUT_OF_VIRTUAL_MEMORY` (270-291); buckets use `new (std::nothrow)` (299-311); `freelist::claim` returns NULL on OOM and ends the local lock-free transaction (lockfree_freelist.hpp:279-293, 207-210); `hashmap::freelist_claim` er_sets `ER_OUT_OF_VIRTUAL_MEMORY` (lockfree_hashmap.hpp:725-742) | | good model. `freelist` ctor → `new tran::table` may throw (lockfree_freelist.hpp:154, lockfree_transaction_table.cpp:44-47), caught only by `hashmap::init`. |
| `cubthread::lockfree_hashmap` (src/thread/thread_lockfree_hash_map.hpp) | delegates to the legacy C `lf_hash` or the new `lockfree::hashmap`; returns bool or int | thread_lockfree_hash_map.hpp:42-63 | OK. |
| `cubthread::entry` (thread_entry.hpp) | mostly no-throw accessors. **Throws**: `claim_system_worker ()` → `new log_system_tdes ()` (thread_entry.cpp:465-470) → `systdes_claim_tdes`: `systb_System_tdes[trid] = tdes` (std::map insert) and `new log_tdes ()` (log_system_tran.cpp:44, 77-101) | | called from storage: heap_file.c:24780, btree_load.c:8160 (also vacuum.c). In SERVER_MODE `new log_system_tdes` (macro) can return NULL, which is never checked. |
| `entry::oos_oids`, `supp_oos_old_refs` (`std::vector` members, thread_entry.hpp:379-383) | **throw** on growth | | storage pushes into them (catch exists at locator_sr.c:17377). Storage agents audit those sites. |
| debug resource trackers (`cubbase::resource_tracker`, src/base/resource_tracker.hpp) | **throw** `bad_alloc`: `std::map::emplace` (resource_tracker.hpp:235-236), `std::forward_list::emplace_front` (400), `std::stringstream` | | **debug SERVER_MODE only** (`ENABLE_TRACKERS`, thread_entry.cpp:60-65), active between `push_resource_tracks ()` and `pop_resource_tracks ()` (i.e. inside every request handler). Hooked into every `pgbuf_fix` **after the latch is taken** (page_buffer.c:2592-2594) and every tracked `db_private_alloc` (memory_alloc.c:479, 617, 925, 962). Debug-only R1. |
| `log_append_postpone` → `log_postpone_cache::add_redo_data` | **throws `bad_block_alloc`** (`m_redo_data_buf.extend_to`, log_postpone_cache.cpp:110; the buffer is a default `extensible_block`, log_postpone_cache.hpp:51, 94) | log_manager.c:3151 | the storage caller holds a page fix and is usually inside a sysop. The prior node from 3130 leaks. **R1, cross-module.** The size is bounded by `REDO_DATA_MAX_SIZE` = 100 KiB (log_postpone_cache.hpp:77), so pre-reserving once per tdes makes it no-throw. |
| `log_postpone_cache::do_postpone` | no throw (PRIVATE_BLOCK_ALLOCATOR) but has the silent NULL risk above | log_postpone_cache.cpp:205-221 | runs at commit postpone. |
| `log_add_to_modified_class_list` (int-returning C API) | **throws**: `tx_transient_class_registry::add` does `m_list.emplace_front (classname, ...)` (`std::string` + list node) | log_manager.c:5537; transaction_transient.cpp:58-71 | storage caller heap_file.c:29251 (+ locator_sr.c:1098, 7591). R2 by contract. |
| `tdes->m_written_serials` (`std::vector`, log_impl.h:564), `cdc_Gl.producer.*` unordered_maps (log_impl.h:930-934) | throw; existing catches at serial.c:3628 and log_manager.c:11685, 14090 | | — |
| `mvcc_active_tran` / `mvcc_table` | `new T[]` + NULL check (mvcc_active_tran.cpp:553-558) is correct only in SERVER_MODE; **throws in SA** | | dual-mode idiom; an SA-mode throw would escape. |
| `cubthread::manager::push_task` → `core_impl::execute_task` | **throws `bad_alloc`** from `m_task_queue.push_back` (`std::deque`, thread_worker_pool_impl.hpp:1134, 1146, 1163); `std::unique_lock` releases the mutex, but the task is neither run nor retired | | storage callers: heap_file.c:11716, btree.c:10447, btree_load.c:8077/8101, external_sort.c:7952, btree_sort.c:125. Via px: `worker_manager::push_task` increments `m_active_tasks` **before** the throw (src/query/parallel/px_worker_manager.cpp:116-122), so a caught throw leaves the count high and `wait_workers` spins forever (px_worker_manager.cpp:110-113). |
| `cubthread::manager::create_daemon` / `create_worker_pool` | **throw**: `new Res (...)` in a header template (global throwing new) + `std::thread` ctor `std::system_error` (thread_daemon.cpp:62, 72) + `tracker.push_back` (thread_manager.hpp:427-449) | | boot-time only (R3). Worker *thread start* inside a pool catches `system_error` (thread_worker_pool_impl.hpp:1573-1583). Storage callers: page_buffer.c:18554-18620, double_write_buffer.cpp:4106/4120, heap_file.c:24978; btree_load.c:7982 creates a pool **per online index build** (runtime, not boot). |
| `std::thread` wrappers elsewhere | coordinator.cpp:134 and connection_worker.cpp:712 construct `std::thread` without try | | not storage-relevant. |
| `log_prior_inflight` (log append path) | converted: `try/catch bad_alloc` → NULL table / NULL holder (log_prior_inflight.cpp:170-178, 234-241) | | OK. |
| `log_recovery_redo_parallel.cpp` (18 alloc sites, 0 catch) | throws during redo | | recovery-side. A throw is an abort during restart (R1 if it matters). Out of scope here. |

---

## Q4. Project-level guidance on exceptions (quoted)

- **src/AGENTS.md:49-51** (engine-wide):
  "**Error-code interfaces vs. throwing STL/C++ operations**:
  - Engine interfaces use negative error codes in `src/base/error_code.h` (`NO_ERROR = 0`) and report errors with
    `er_set (ER_ERROR_SEVERITY, ARG_FILE_LINE, ER_CODE, ...)`. Do not let C++ exceptions escape across C-style engine
    interfaces.
  - Prefer `.cpp` files for new STL-heavy code. Whenever calling throwing STL operations (in `.cpp` or C++-compiled
    `.c`), catch exceptions at or before the C-interface boundary and translate them via `er_set (...)` and an
    error-code return (see `src/storage/heap_file.c`, `src/optimizer/histogram/histogram_sampler_sr.cpp`, and
    `src/query/string_regex_std.cpp`)."
- **src/storage/AGENTS.md:100-101** (stricter for storage):
  "Storage tightens the exception rule in src/AGENTS.md: catch exceptions from throwing STL operations at the call
  site and translate them there into an `er_set (...)` and an error-code return."
- **src/AGENTS.md:45** (RAII allowed): "Existing C++ RAII helpers (`src/base/scope_exit.hpp`, `src/base/mem_block.hpp`,
  `std::unique_ptr`, `std::lock_guard`) are used where appropriate; follow the surrounding module's conventions."
- **src/AGENTS.md:59-66**: wrap `try`/`catch` in `.c`/`.h` with `/* *INDENT-OFF* */ ... /* *INDENT-ON* */` (GNU indent
  breaks C++ syntax).
- **src/AGENTS.md:60-71**: `memory_wrapper.hpp` must be the last include and must never appear in headers. This rule
  is why header and template code uses the *throwing* global `new`.
- **src/base/AGENTS.md:189**: "How engine interfaces report errors (`er_set`, negative codes, no escaping C++
  exceptions) is in src/AGENTS.md."
- **src/sp/AGENTS.md:58**: "Java exceptions come back as error codes on the C side and are reported with `er_set ()`."
- Not present: root AGENTS.md, CLAUDE.md, CONTRIBUTING.md, docs/ (build.md, pull-requests.md, adr/) and any
  `src/**/README*` contain no exception guidance. The only `src/storage/docs` hit is the AGENTS.md rule above.
- History: before CBRD-27539 the rule was a blanket "No C++ exceptions / no RAII". It was rewritten into the
  boundary rule above (my-cubrid-docs/cbrd-27539/audit-report.md:12, 59).

---

## Q5. Prior analysis in /home/vimkim/gh/my-cubrid-docs (read-only; HEAD 479bd761)

| path | relevance |
|---|---|
| cbrd-27539/audit-report.md:12, 59 | AGENTS.md rewrite: removed the blanket "C++ exceptions / RAII forbidden" rule and replaced it with "C error-code boundary + catch/convert STL exceptions" (the source of the current src/AGENTS.md:49-51). |
| cbrd-27089/design/review-fix-interview_d08a169_claude.md:13-18 | Design decision **"(a) one single exception boundary: a small checked helper in the module that wraps allocation-throwing calls exactly once, maps bad_alloc → er_set (ER_OUT_OF_VIRTUAL_MEMORY) + error return"**. It replaced six scattered `try/catch` sites. Alternatives rejected: malloc/realloc rewrite, leave as is. Q3 records an ADR that keeps the RAII owner. |
| cbrd-27089/review-d08a169-claude/README.md:9 | An earlier review flagged "six new C++ exception sites ... against the documented er_set + return-code error model". This was written under the old rule. |
| cbrd-28276/code-review.md:41-78 (F1, P2) | Lesson: libstdc++ `map::emplace` allocates the node **before** it looks up the key, so it can throw `bad_alloc` even for an existing key. Cites memory_wrapper.cpp throwing. The catch handler left the state inconsistent (`running=true`), and the block stayed stuck until restart. **A catch must restore invariants.** The probe used a replacement `operator new` that fails on demand. |
| cbrd-27006/CBRD-27006-oos-insert-publication-owned-by-api.md:28, 43, 63 | `oos_insert ()` is the "scalar public exception boundary". It catches `bad_alloc` → `ER_OUT_OF_VIRTUAL_MEMORY` and also clears the partial publication. |
| cbrd-27006/f3dad09-oos-publication-state-lifetime-fix-ko.md:88, 191; CBRD-27006-oos-recdes-locality.md:182, 229, 330, 375 | OOS: vector growth can throw; "a narrow `bad_alloc` boundary only around std::vector allocation". |
| cbrd-28312/code-review-pr9033-2a3afde/reviewer-systems-storage/report.md:45, 126; …/reviewer-recovery-ha/report.md:53, 60, 88; …/report.md:71, 96 | `oos_small_vector` has a strong guarantee (fuzzed against 42 injected `bad_alloc`). `standard_alloc` throws `bad_block_alloc` before it modifies the block. `heap_attrinfo_prepare_record` catches it. `payloads->push_back` spilling past 8 entries can throw and is caught. |
| cbrd-26659/campaign/CBRD-26659-injection-site-validation_f4299ac_claude.md:24-61 (+ evidence/ticket16/patches/0002-…bad_alloc…, 0003-heap_oos-site-read-grouped-bad_alloc.patch) | Fault-injection seams that **throw std::bad_alloc** at OOS sites (`oos_test_throw_bad_alloc_on_next_oid_publication`, etc.), with the convention "no exceptions crossing a boundary that does not already catch them". This is reusable test infrastructure for the storage boundary work. |
| cbrd-26382/CBRD-26382-noexcept-binary-layout-analysis_codex.md (+ gcc8-full-server-follow-up, scope-exit-frontend-causal-chain) | `scope_exit` dtor: forced `noexcept` means terminate if the callable throws. Conditional `noexcept` lets the exception propagate. Performance-neutral; it is not the cause of the QA regression. |
| cbrd-28032/pr8627-review.md:16, 90 (SB-1/CONC-F2, P2) | `scan_bitmap_marks`: `std::vector` + `new`/`new[]` with `try/catch` concerns (OOM / `bad_alloc` / memoize NULL handling) in scan_manager.c. |
| cbrd-27872/code-review.md:51 | bestspace: each `bad_alloc` loss is handled conservatively (set full, `check_emptied` `bad_alloc`). |
| code-analysis/static-analysis/survey.md:16, 71, 98 | `memory_wrapper.hpp`'s inline `operator new[]` causes Clang SA `MismatchedDeallocator` false positives. This matters if static analysis is used for the audit. |

---

## Design implications for storage

1. **No net exists, and a crash is the current OOM outcome.** Any exception that leaves storage ends in
   `std::terminate` → `abort` → `.coredump` + core → `cub_master` auto-restart → crash recovery. A catch at the
   boundary is the *only* thing that turns OOM into a statement error.
2. **Do not add a catch-all at `net_server_request`, the worker loop or the daemon loop as "the fix".** By that point
   C-style frames would have been unwound without unfixing pages or releasing latches, csects, mutexes, locks or open
   sysops (network_sr.c:1028-1051 shows what would be skipped). That would turn a crash into a hang or corruption.
   Optional: a `std::set_terminate` handler that `er_log`s the exception type (`std::current_exception`) into the
   server error log before aborting. Diagnostics only.
3. **Put the boundary at or below the first C-contract function, and before acquiring resources.** This follows
   src/storage/AGENTS.md:100 ("at the call site"). Reference implementations: heap_file.c:16268-16280 (catches
   `bad_block_alloc` with `requested ()`, then `bad_alloc`) and lockfree_hashmap.hpp:270-291.
4. **Add one shared helper instead of many hand-written try blocks.** No such helper exists today. An example shape
   is `template <class F> int cub_try_alloc (F &&f, size_t hint)`, returning `NO_ERROR` or `ER_OUT_OF_VIRTUAL_MEMORY`
   after `er_set`, catching `bad_block_alloc` (exact size) and `bad_alloc`, and optionally `length_error`. It matches
   the prior design decision (cbrd-27089 Q2). In `.c` files it must sit inside `*INDENT-OFF*`.
5. **Fix `new` for both modes.** In SERVER non-ASan builds `new T` is NULL-returning. In SA, ASan and header/template
   code it throws. Storage code is built into both libcubrid and libcubridsa, so every `new` needs try/catch + NULL
   check (mem_block.cpp:41-52 pattern), or `malloc` + `placement_new` (bestspace_map.cpp:54-70). `new (std::nothrow)`
   cannot be used under the macro.
6. **Pre-reserve on R1 paths instead of catching.** Reserve or extend before `pgbuf_fix`, `log_sysop_start` or a
   csect, so the work done under the latch cannot allocate. A catch cannot release C-held latches safely.
7. **Cross-module throwers need fixes in their own modules, not storage-side catches:**
   - `log_append_postpone` → `log_postpone_cache::add_redo_data` (log_manager.c:3151). Pre-allocate the 100 KiB
     buffer per tdes, or catch inside and mark the buffer full.
   - `log_add_to_modified_class_list` (transaction_transient.cpp:71).
   - `entry::claim_system_worker` → `log_system_tdes` (thread_entry.cpp:468, log_system_tran.cpp:44, 99).
   - `cubthread::manager::push_task` deque growth (thread_worker_pool_impl.hpp:1134-1163), plus the px
     `m_active_tasks` count that is never decremented after a throw (px_worker_manager.cpp:120-122).
   - `create_worker_pool` at runtime (btree_load.c:7982).
8. **Silent-failure allocators are worse than throwing ones.** `PRIVATE_BLOCK_ALLOCATOR` (records a dim it does not
   have), `cubmem::private_allocator` (NULL to STL) and `CSTYLE_BLOCK_ALLOCATOR` (loses the realloc pointer) cannot
   be caught. Make them throw `bad_block_alloc` or return checked errors before relying on a catch boundary.
9. **Debug-only R1: resource trackers allocate (`std::map`) inside `pgbuf_fix` after latching (page_buffer.c:2593) and
   in every tracked `db_private_alloc`.** Make them no-throw (catch and ignore inside `resource_tracker::increment`),
   or debug-build OOM tests will crash before they reach the boundary under test.
10. **Catch handlers must restore invariants.** CBRD-28276 F1 showed this, and the libstdc++ `map::emplace`
    pre-allocation means even existing-key inserts can throw. Prefer the strong guarantee (build in a temp, then
    no-throw swap), as `oos_small_vector` does.
11. **R4 logic exceptions are bugs, not OOM.** Do not swallow them in a generic `catch (std::exception &)` (the
    memoize.cpp:859 style). Use `assert` + `ER_GENERIC_ERROR`, or let them terminate. Treat packer
    `unpack_overloaded (std::vector&)` with an untrusted count (packer.hpp:452) as input validation.
12. **Testing:** reuse the existing fault-injection pattern: debug seams `oos_test_throw_bad_alloc_*`,
    `heap_Oos_fail_preparation`, `bsmap_failing_allocations` (bestspace_map.cpp:55-64), and the
    replacement-`operator new` probe from CBRD-28276. Each new boundary gets one injected-throw test.

```json
{"group": "E-boundaries", "files": 0, "findings": {"R1": 2, "R2": 4, "R3": 2, "R4": 1}, "try_catch": 81, "noexcept": 268,
 "notes": "cross-cutting; counts are for src/ excluding src/storage. R1: log_postpone_cache add_redo_data via log_append_postpone; debug resource_tracker in pgbuf_fix. R2: log_add_to_modified_class_list, claim_system_worker, push_task deque, packer extend. R3: create_daemon/create_worker_pool at boot. R4: packer vector unpack count."}
```
