# C++ exception audit: group D-pgbuf-file-disk-io

Repo: /home/vimkim/gh/cb/develop (HEAD ee957d8b63), src/storage. Read-only audit.
Scope: every src/storage file NOT owned by another group (`ls src/storage` minus bestspace*, heap_*, record_descriptor*,
oos_*, btree*, external_sort.c, extendible_hash.c, system_catalog.c, catalog_class.c, statistics_*, compactdb_sr.c).
That is 41 source/header files (AGENTS.md and docs/*.md are not code and are excluded).

Method: grep for STL containers, std::function/bind, make_*, to_string/sto*, regex, `.at(`, throw/try/catch/noexcept,
`new`, insert/emplace/push_back/resize/reserve, plus cross-module C++ APIs (cubthread daemon/worker pool, lockfree
hashmap/freelist/circular_queue, cubcompress). Then each hit was read in its enclosing function, and its callers were
checked for held resources.

Summary: this group is overwhelmingly C-style. All memory is malloc-based and the lock-free structures it uses are
nothrow on their hot paths. Real throw-capable code is confined to six places: the file-tracker invalid-file
utilities (file_manager.c), the backup reader-task fan-out and the restore unlinked-volume map (file_io_backup.c),
pgbuf and DWB boot-time construction (circular_queue, daemons, lock-free hashmap), and the header-only `ftab_set`
class.

## A. Per-file counts table

"STL-alloc sites" = statements that can allocate through a std container, std::string, or std::function.
"new" = `new` expressions written in this file (all are in TUs that include memory_wrapper.hpp, so in SERVER_MODE
non-ASan builds they use the noexcept macro; "throwing" = a `new` that runs in a header parsed before the macro, or
that executes only in SA/CS/ASan builds). R columns count section-B findings attributed to that file.

| file | lines | STL-alloc sites | new (noexcept-macro / throwing) | .at/sto*/regex | throw | try/catch | noexcept | R1 | R2 | R3 | R4 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| page_buffer.c | 18927 | 0 (6 circular_queue ctors do a header `new[]` x2 each, which throws) | 10 / 0 (6 circular_queue + 4 daemon tasks; the ctor-internal new[] throws) | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 1 |
| page_buffer.h | 562 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| page_buffer_util.hpp | 59 | 0 (unique_ptr, no alloc) | 0 / 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| file_manager.c | 13397 | 5 (unordered_set insert x4, unordered_map emplace x1) | 0 / 0 | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 |
| file_manager.h | 370 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| ftab_set.cpp | 43 | 0 (includes only, no code) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| ftab_set.hpp | 170 | 6 (copy ctor, copy assign, append insert, convert resize, split range-ctor + push_back) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| disk_manager.c | 7774 | 0 (std::atomic only; snapshot arrays are malloc'd) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| disk_manager.h | 183 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| double_write_buffer.cpp | 4202 | 0 (lockfree_hashmap.init with NEW lfhash does a header `new`, which throws) | 2 / 0 (daemon tasks) | 0 | 0 | 0 | 0 | 0 | 0 | 2 | 1 |
| double_write_buffer.hpp | 64 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| file_io.c | 6598 | 0 (static std::atomic counter) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| file_io.h | 362 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| file_io_backup.c | 5763 | 2 (std::bind into std::function; std::map operator[] + 2 std::string) + 1 cross-module (push_task -> std::deque) | 1 / 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 | 0 |
| file_io_backup.h | 335 | 0 (typedef FILEIO_UNLINKED_VOLINFO_MAP only) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| slotted_page.c | 5489 | 0 (lockfree_hashmap.find_or_insert is nothrow: OK x1) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| slotted_page.h | 181 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| overflow_file.c | 1234 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| overflow_file.h | 76 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es.c | 643 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es.h | 53 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_common.c | 110 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_common.h | 52 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_owfs.c | 924 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_owfs.h | 40 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_posix.c | 1091 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_posix.h | 62 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| es_list.h | 201 | 0 (C list macros; "new" only in comments) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| tde.c | 1943 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| tde.h | 226 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| storage_common.c | 392 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| storage_common.h | 1294 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| oid.c | 399 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| oid.h | 245 | 0 (std::hash<OID>, no alloc, not noexcept) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| byte_order.c | 199 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| byte_order.h | 187 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| vpid.hpp | 47 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| vpid_utilities.hpp | 59 | 0 (std::less/hash<VPID>) | 0 / 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 |
| statistics.h | 187 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| external_sort.h | 238 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **total (41 files)** | 74381 | 13 (+8 cross-module) | 13 / 0 | 0 | 0 | 0 | 2 | 3 | 1 | 5 | 2 |

## B. Findings (sorted R1 first)

| id | file:line(s) | function | construct | exception | context held | escape path / current handling | risk | recommended fix |
|---|---|---|---|---|---|---|---|---|
| D-1 | file_manager.c:11796, 11800 (fix 11741, unfix 11823) | file_tracker_item_dump_file | `std::unordered_set<OID>::insert` (node alloc + rehash) | std::bad_alloc | The file header page is fixed (READ). The callback runs inside file_tracker_map (10733), which keeps the tracker head page and possibly a second tracker page READ-latched. | No try/catch. Unwinds through file_tracker_map (C, does not unfix) -> xfile_tracker_dump_file_list (int) -> network_interface_sr.cpp:14794 (no catch anywhere in that file) or network_interface_cl.c:13032 (SA). Leaks 2-3 page fixes, including the global file-tracker head page. | R1-critical | Wrap insert in try/catch(std::bad_alloc) in the callback: unfix page_fhead, er_set ER_OUT_OF_VIRTUAL_MEMORY, return the error, so file_tracker_map's exit label unfixes the tracker pages. Or replace the sets with a malloc'd OID array/MHT. The cache is only an optimization, so on OOM it can be skipped (dump anyway). |
| D-2 | file_manager.c:11972, 11976, 11985 (fix 11921, unfix 11991) | file_tracker_item_collect_invalid_file | `unordered_set<OID>::insert` x2, `unordered_map<VFID,FILE_TYPE>::emplace` | std::bad_alloc | The file header page is fixed (READ), and file_tracker_map holds the tracker pages with **PGBUF_LATCH_WRITE** (xfile_tracker_clean_invalid_file passes WRITE). | No try/catch. Escapes to xfile_tracker_clean_invalid_file (int) -> network_interface_sr.cpp:14852 (no catch). Leaks a WRITE latch on the file-tracker head page, so every later file create/destroy and every tracker walk blocks forever. | R1-critical | Same as D-1. The emplace result is required (not just a cache), so convert to ER_OUT_OF_VIRTUAL_MEMORY and return. Alternatively reserve() is not enough (the count is unknown up front), so a try/catch at the callback boundary is the minimal fix. |
| D-3 | file_io_backup.c:2080-2081 | fileio_start_backup_thread (SERVER_MODE only) | `std::bind` -> `std::function` inside `new cubthread::entry_callable_task(exec_f)`, then `logpb_push_backup_read_task` -> `worker_pool::push_task` (may push onto `std::deque m_task_queue`, thread_worker_pool_impl.hpp:357) | std::bad_alloc from the std::function copy (if not stored locally) or the deque push. In addition, a **NULL deref**: the noexcept-macro `new` returns NULL on OOM, it is not checked, and push_task(NULL) runs. | For the log-info and log-active volumes it runs under **LOG_CS** (log_page_buffer.c:8915 enter, 9018/9040 fileio_backup_volume, exit 9072). Tasks pushed in earlier loop iterations are already running and wait on thread_info cond/mutex for the write side, which never starts. | No try/catch. Escapes through fileio_backup_volume (int) -> logpb_backup (int). Leaks LOG_CS (whole-server log stall) and strands the read tasks. | R1-critical | Before the loop, allocate all act_r_threads tasks (checking NULL) and only then push. Catch std::bad_alloc around push_task. On failure, set thread_info_p->io_type = FILEIO_ERROR_INTERRUPT, reduce act_r_threads to the number actually pushed, and fall through to the normal write/cleanup path. A plain lambda capturing session_p could replace std::bind (it fits SBO). |
| D-4 | file_io_backup.c:4385-4407 | fileio_restore_volume | `std::map<int, pair<string,string>>::operator[]` + 2x `std::string(char*)` + `make_pair` | std::bad_alloc | No pgbuf/lock. The restored volume (session_p->dbfile.vdes) and the page bitmap are open. Runs in restoredb (SA_MODE). | No try/catch. Escapes fileio_restore_volume (int) -> logpb_restore (log_page_buffer.c:10352, int) -> restoredb main, so the process terminates with a partially restored volume. The vdes and bitmap are not cleaned up (`goto error` is skipped). | R2-boundary | Wrap the emplace in try/catch and `goto error` with ER_OUT_OF_VIRTUAL_MEMORY. Or keep fixed char[PATH_MAX] pairs in a C array indexed by volid (volids are bounded by LOG_MAX_DBVOLID). |
| D-5 | page_buffer.c:1856-1912 | pgbuf_initialize | `new lockfree::circular_queue<T>(n)` x6. Outer new = noexcept macro (NULL-checked). The ctor (lockfree_circular_queue.hpp:216, 501) runs `new data_type[]` and `new atomic_flag_type[]`, parsed before the macro, so **throwing** in every build. | std::bad_alloc | None (boot) | No try/catch. Escapes pgbuf_initialize (int) -> boot_restart_server. The ctor throw also leaks the outer block (no deleting operator for the placement form is invoked by the macro form, so the memory is lost) and the earlier m_data. The NULL branch calls ASSERT_ERROR(), but cub_alloc does not er_set, so debug builds assert-fail. | R3-local | Acceptable at boot, but convert to an error: give circular_queue a nothrow init, or catch std::bad_alloc in pgbuf_initialize and `goto error` with er_set(ER_OUT_OF_VIRTUAL_MEMORY). Replace ASSERT_ERROR with an er_set on NULL. |
| D-6 | page_buffer.c:18552/18554, 18570/18572, 18594/18596, 18611-18620 | pgbuf_page_maintenance/_page_flush/_page_post_flush/_flush_control_daemon_init | noexcept-macro `new` of task objects (**NULL not checked**, and flush_control calls `daemon_task->initialize()` on it). `cubthread::manager::create_daemon` (allocates the daemon and starts a std::thread) | std::bad_alloc / std::system_error from create_daemon; NULL deref on the task | None (boot, void functions) | No try/catch. Escapes pgbuf_daemons_init (void) -> boot. An abort at boot is acceptable-ish, but a NULL task given to create_daemon is a silent crash. | R3-local | Check the task for NULL. Make the *_daemon_init functions return int and catch std::exception around create_daemon. |
| D-7 | double_write_buffer.cpp:1213 | dwb_create_internal (from dwb_create: boot_sr.c:5199 and the restart path dwb_load_and_recover_pages:3390) | `dwb_Global.slots_hashmap.init` -> with PRM_ID_ENABLE_NEW_LFHASH: `lockfree::hashmap::init` does `new freelist_type` (lockfree_hashmap.hpp:276, throwing) -> freelist ctor `new tran::table` -> `new descriptor[]`. lockfree_transaction_table.cpp:46 **explicitly throws** bad_alloc in SERVER_MODE "for callers catching it". | std::bad_alloc | The DWB structure-modification flag is held (dwb_starts_structure_modification at 2938, which acts as an exclusive lock). The formatted DWB volume vdes and blocks are allocated. Can run during restart recovery. | No try/catch. Escapes dwb_create (int) -> boot. The modification flag is never cleared, blocks and vdes leak, and the server aborts at boot. | R3-local (boot) | Catch std::bad_alloc around slots_hashmap.init and `goto exit_on_error` with ER_OUT_OF_VIRTUAL_MEMORY. The table code's own comment asks callers to catch. |
| D-8 | double_write_buffer.cpp:4104/4106, 4118/4120 | dwb_flush_block_daemon_init, dwb_file_sync_helper_daemon_init | noexcept-macro `new` task (NULL unchecked) + create_daemon | std::bad_alloc / std::system_error; NULL task | None (boot) | No try/catch, void return | R3-local | Same as D-6. |
| D-9 | ftab_set.hpp:53, 70, 87, 93, 139, 140 | ftab_set copy ctor / operator=(const&) / append / convert / split | std::vector copy, insert, resize, range-ctor, push_back (push_back copies `set` where a move would do) | std::bad_alloc, std::length_error (resize when nsects < 0 converts to a huge size_t) | None inside the class. Callers are in other groups: btree_sort.c:2095-2097, histogram_sampler_sr.cpp:997/1012/2285, px_scan_input_handler_heap.cpp:78-79 | Header-only C++ island with no catch. Whether a throw is safe depends on the caller (those groups must check whether a page fix or sysop is open at the call). | R3-local | Return int / mark functions that can fail. Callers should wrap convert+split in a single try/catch. Use `sets.push_back(std::move(set))` and `sets.reserve(n_sets)`. |
| D-10 | page_buffer.c:10373 (via pgbuf_wakeup_page_flush_daemon 12782), 11942; also 9130, 9181, 10433, 10578 | pgbuf_get_victim_from_lru_list, pgbuf_bcb_flush_with_wal and other callers of the daemon wakeup | `cubthread::daemon::wakeup` -> `waiter::wakeup` -> `std::unique_lock<std::mutex>` (thread_waiter.cpp:88) | std::system_error (only EINVAL/EDEADLK, which means an invariant violation) | At 10373, **lru_list->mutex** (pthread) is held. At 11942 the flush path has the BCB just flushed. | No catch. The flush daemon execute() has no catch, and cubthread does not catch in task execution (the only catch in src/thread is for std::thread start). | R4-logic | No action except documentation. Practically unreachable. If desired, make waiter::wakeup noexcept so it becomes terminate (it already effectively is). |
| D-11 | double_write_buffer.cpp:2118, 2151, 2818 | dwb_write_block, dwb_add_page | `dwb_*_daemon->wakeup()` (std::mutex as in D-10) | std::system_error (invariant violation only) | DWB block flush in progress (the flush-block daemon or the caller that filled the block) | No catch | R4-logic | Same as D-10. |

Sites assessed as OK (counted, no finding):
- slotted_page.c:558 spage_add_saved_space `spage_Saving_hashmap.find_or_insert` runs under a page latch. In the old lfhash it is C. In the new one, `freelist::alloc_block` uses `new (std::nothrow)` (lockfree_freelist.hpp:207), entries are malloc'd (spage_save_head_alloc), and the ctor only calls pthread_mutex_init.
- double_write_buffer.cpp:1395 `slots_hashmap.find_or_insert`, 1905/4012 find, 1921 erase_locked: nothrow for the same reason.
- file_io_backup.c:1423/1574/4107 cubcompress::bound/compress/decompress: std::get_if (not std::get), a thread_local unique_ptr, and LZ4 C calls. No alloc, no throw.
- disk_manager.c stab snapshots (2861-3217, 4776-4795, 7666-7762): std::atomic loads/stores on malloc'd arrays. No throw.
- file_io.c:4109 static std::atomic counter. page_buffer.c atomic latch CAS loops. placement_new of std::atomic (937, 6325).
- file_io_backup.c:529 `cubthread::system_core_count` (hardware_concurrency, noexcept).
- file_manager.c:12107-12109 and 11842-11843 default construction of unordered_set/map (no allocation in libstdc++).
- file_manager.c:12020 range-for over an unordered_map (no alloc).

## C. Existing try/catch / noexcept inventory

try/catch in this group: **none** (0 in all 41 files).

noexcept:
- page_buffer_util.hpp:31 `page_auto_unfix::operator()(PAGE_PTR) const noexcept`. This is the RAII deleter for `auto_unfix_page_ptr` (std::unique_ptr<char, page_auto_unfix>), and the `pgbuf_fix_auto_unfix` factory wraps pgbuf_fix. It is currently **unused** in the whole src tree (grep finds no callers). It is the one existing exception-safe page-fix primitive.
- vpid_utilities.hpp:49 `std::hash<VPID>::operator() const noexcept`.

Implicit noexcept (destructors) checked for throw-capable bodies, none found:
- `ftab_set::~ftab_set` (vector::clear), `spage_save_head::~spage_save_head` (pthread_mutex_destroy, slotted_page.c:267),
  `pgbuf_flush_control_daemon_task::retire` (fileio_flush_control_finalize + delete this, not a dtor).

Relevant catches outside the group that callers rely on: none between these storage functions and the request
dispatcher. network_interface_sr.cpp has no try/catch, and cubthread task execution has no catch (the only catch in
src/thread is thread_worker_pool_impl.hpp:1578, around std::thread creation).

## D. Patterns & notable observations

- The group is almost entirely C-style. 31 of the 41 files contain no throw-capable construct at all. The buffer-pool hot paths (fix/unfix, victimization, LRU, flush, post-flush, DWB add/flush), disk extension, file allocation, and the file-tracker mutators allocate only with malloc/C structures. **No throw-capable op was found inside any rv*/redo/undo function, vacuum hook, checkpoint, or the bodies of the pgbuf/DWB daemons.**
- The only R1 sites are *diagnostic/maintenance utilities* that were later written in C++ style in a C file: file_manager.c's invalid-file dump/clean (unordered_set/map under tracker latches) and the backup reader fan-out (std::bind + worker-pool push under LOG_CS).
- D-1/D-2 follow one idiom: C callback (`FILE_TRACK_ITEM_FUNC`) + `void **args` carrying STL containers + a C iterator (file_tracker_map) that holds page latches and has goto-based cleanup. The minimal boundary fix is a try/catch inside each callback that converts to ER_OUT_OF_VIRTUAL_MEMORY and returns it, so file_tracker_map's `exit:` label releases the tracker pages. Converting at the `x*` entry points is NOT enough because the latches are held lower down.
- D-3 is a preallocate-then-publish case. Build all `act_r_threads` tasks first (NULL-checked), then push. A partial failure after some pushes must still drive the existing interrupt/cleanup protocol (FILEIO_ERROR_INTERRUPT), or the reader tasks deadlock.
- **Unchecked noexcept-new NULLs**: every daemon-init `new` in page_buffer.c (4) and double_write_buffer.cpp (2), plus file_io_backup.c:2081, ignores the NULL the SERVER_MODE macro can return. That is a NULL dereference on OOM, not an exception. pgbuf_initialize does check NULL but uses ASSERT_ERROR(), which fails in debug because cub_alloc sets no error.
- **Macro/header split**: `lockfree::circular_queue` (lockfree_circular_queue.hpp:216/501) and `lockfree::hashmap::init` (lockfree_hashmap.hpp:276) are parsed before memory_wrapper.hpp, so their `new` throws even in SERVER_MODE. The outer `new X(...)` in the .c file then returns NULL on outer OOM but throws on inner OOM, which gives two failure modes for one call. lockfree_transaction_table.cpp:46 deliberately re-throws bad_alloc in SERVER_MODE "for callers catching it", but no caller in this group catches.
- `ftab_set` is a clean C++ island with no C error contract. The cheapest fix is at the three external call sites (btree_sort.c, histogram_sampler_sr.cpp, px_scan_input_handler_heap.cpp): one try/catch around convert()+split(), done before any page fix. split() should `reserve(n_sets)` and move-push. convert() passes `nsects` (int) straight to resize, so a negative value would become std::length_error/bad_alloc (R4-style invariant).
- `auto_unfix_page_ptr` (page_buffer_util.hpp) already exists and is noexcept-correct but unused. New C++ code in storage that fixes pages and calls throwing STL should adopt it instead of adding catch blocks.
- Cross-module calls that are this group's dependency but other groups' responsibility: `heap_bestspace_quiesce/end_quiesce` (-> cubstorage::bestspaces, called from file_delete_invalid_file:12028 just before log_sysop_start at 12030, and 12040/12051/12059 after sysop abort/commit). quiesce is outside the sysop, so a throw there leaves no sysop open, but a throw from end_quiesce after the sysop would leave that file's bestspace quiesced (never ended). This is flagged for the bestspace group.
- `file_is_valid_heap_file` (11686) starts a heap scancache while the file-header and tracker pages are fixed. It is C, but it relies on the heap group's scancache being nothrow.
- Theoretical std::system_error from `std::mutex` inside `cubthread::waiter::wakeup` reaches pgbuf/DWB hot paths, including one under `lru_list->mutex` (D-10/D-11). It is only reachable on an invariant violation, so it is listed as R4 with no fix proposed.
- es_* (external storage), tde.c, overflow_file.c, slotted_page.c (apart from the nothrow hashmap), oid.c, storage_common.c, byte_order.c, file_io.c, and disk_manager.c are exception-clean.

## E. Machine-readable footer

```json
{"group": "D-pgbuf-file-disk-io", "files": 41, "findings": {"R1": 3, "R2": 1, "R3": 5, "R4": 2}, "try_catch": 0, "noexcept": 2}
```
