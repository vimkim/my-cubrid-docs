# C++ exception audit — group C-btree-sort-catalog

Repo: /home/vimkim/gh/cb/develop (HEAD ee957d8b63), src/storage. This audit was read-only.
Scope: btree.c, btree.h, btree_load.c, btree_load.h, btree_lock.cpp, btree_sort.c, btree_sort.h, btree_sort_merge.cpp,
btree_sort_radix.cpp, btree_unique.cpp, btree_unique.hpp, external_sort.c, extendible_hash.c, system_catalog.c,
catalog_class.c, statistics_sr.c, statistics_ndv.c, statistics_cl.c, compactdb_sr.c.

Facts that the findings use and that this audit checked:
- libstdc++ `std::function` stores a callable in place only when the callable is trivially copyable and at most 16
  bytes. `std::bind(...)` objects are not trivially copyable (a comment at btree.c:10433-10435 confirms this), so
  `std::function<..>(std::bind(...))` always heap-allocates. The allocation uses `new` from the <functional> header
  text, so the memory_wrapper macro does not rewrite it, and it goes to the THROWING global `operator new`. This is
  true in every build mode.
- `parallel_query::callable_task`'s constructor (query/parallel/px_callable_task.hpp:69-111) copies or moves `F`
  into `std::function m_exec_f`. Its retire lambda `[this]` is stored in place.
- `er_stack_push()` (base/error_manager.c:2405) calls `context::push_error_stack()`, which calls
  `std::stack<er_message>::emplace` (base/error_context.cpp:280). `sizeof(er_message)` is greater than 256
  (`ER_EMERGENCY_BUF_SIZE` = 256). The libstdc++ deque chunk size is 512/sizeof, which rounds down to 1, so EVERY
  push allocates a deque node through the throwing operator new.
- `cubthread` `core_impl::execute_task` (thread/thread_worker_pool_impl.hpp:1114-1135) pushes into a
  `std::deque<wrapped_task> m_task_queue` when no worker is free or when the pool is stopping. In that case
  `push_task` can throw bad_alloc.
- `cubthread` workers do not catch exceptions (the only try/catch in thread_worker_pool_impl.hpp is around the
  `std::thread` construction at line 1573). An exception that escapes a task's `execute()` therefore escapes the
  `std::thread` entry function and causes `std::terminate`.
- Parallel btree sort, parallel btree load (`bt_load_provider_*`, `btsort_px_*`), parallel external sort, and the
  parallel btree capacity scan are compiled only in SERVER_MODE (btree_sort.c:1158/3483-4765,
  external_sort.c:4119, btree.c:10117-10725). In those code paths, a plain `new T` is therefore the noexcept,
  NULL-returning form, except in ASan builds.

## A. Per-file counts table

The "STL-alloc sites" column counts direct throw-capable container or allocator calls in the file. Calls into
throw-capable APIs of other modules (er_stack_push, cubthread push_task or create_worker_pool, lockfree_hashmap::init)
are not counted there; the findings list them.

| file | lines | STL-alloc sites | new (noexcept-macro / throwing) | .at/sto*/regex | throw | try/catch | noexcept | R1 | R2 | R3 | R4 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| btree.c | 42541 | 2 (42403 emplace_back, 42490 push_back; the findings for both are attributed to btree_load.c C-04/C-05) | 1 / 0 (10437, NULL-checked; in-place std::function) | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 |
| btree.h | 1066 | 0 (2 std::vector member decls of btree_insert_list, 698-699) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_load.c | 8301 | 0 (std::unique_ptr RAII only) | 3 / 0 (3341, 3378 NULL-checked; 8071 **NOT NULL-checked**) | 0 | 0 | 0 | 0 | 4 | 0 | 0 | 0 |
| btree_load.h | 595 | 0 (1 decl: `std::vector<ftab_set> *ftab_sets`, 394) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_lock.cpp | 155 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_sort.c | 5250 | 4 (2050 vector ctor, 2095 ftab_set::convert→resize, 2097 split→vector+push_back+copy, 2114 push_back) | 1 macro def (123), 2 uses (1215, 4732): noexcept new, **NOT NULL-checked**, and ctor THROWS (std::bind in std::function) | 0 | 0 | 0 | 0 | 1 | 2 | 0 | 0 |
| btree_sort.h | 159 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_sort_merge.cpp | 1017 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_sort_radix.cpp | 2579 | 0 (OK-count: std::sort x2, std::is_sorted x2, std::reverse x2, std::copy x3, std::array 1; none allocate) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| btree_unique.cpp | 243 | 7 (171, 178, 203, 236 map operator[]; 243 map copy-assign; 152/209-220 string_buffer) | 0 / 1 placement (158 `new (this)`, default map ctor, no alloc: OK) | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 0 |
| btree_unique.hpp | 112 | 0 (std::map container decl, 87) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| external_sort.c | 9412 | 0 direct (OK-count: std::sort 1, std::reverse 4, numeric_limits/min/max; placement_new of atomics-only structs x4 at 8426, 8493, 8520, 8568) | 1 / 0 (7949: noexcept new, **NOT NULL-checked**, ctor THROWS via std::bind) + 2 uses of px_sort.h SORT_EXECUTE_PARALLEL (4147, 8063), same pattern | 0 | 0 | 0 | 0 | 2 | 0 | 0 | 0 |
| extendible_hash.c | 5513 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| system_catalog.c | 6111 | 0 (cubthread::lockfree_hashmap: init 2622, find 2337/5867, find_or_insert 2383/5913, erase 2038, clear 5271) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 |
| catalog_class.c | 5637 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| statistics_sr.c | 1715 | 0 (includes histogram_sampler_sr.hpp but calls nothing from it) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| statistics_ndv.c | 291 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| statistics_cl.c | 447 | 0 (client side, no memory_wrapper) | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| compactdb_sr.c | 815 | 0 | 0 / 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| **total** | 91959 | 13 | 5 direct + 4 macro uses | 0 | 0 | 0 | 0 | **8** | **3** | **2** | **0** |

All `try`, `catch`, `throw` and `noexcept` grep hits in this group are in comments (btree.c "catch-all page",
"throw invalid partition", and similar). The group has no real try/catch, throw or noexcept.

## B. Findings (sorted R1 first)

| id | file:line(s) | function | construct | exception | context held | escape path / current handling | risk | recommended fix |
|---|---|---|---|---|---|---|---|---|
| C-01 | external_sort.c:7949-7952 | sort_merge_queue_try_dispatch | `new parallel_query::callable_task(wm, std::bind(sort_merge_nruns_queue_cb, _1, ctx, qctx))`; then `push_task(task)` | bad_alloc from std::function heap storage (24-byte bind object) and from cubthread deque enqueue; separately, the noexcept new can return NULL, which is not checked before push_task (assert, then null deref) | **pthread mutex `qctx->mtx` held**: the main thread calls this from sort_merge_queue_run (7848-7851), and worker tasks call it from sort_merge_nruns_queue_cb (8025, under mtx). qctx->in_flight was already incremented and the runs were already dequeued. | No catch. On the main thread: the mutex stays locked forever, in-flight workers deadlock on it, and the stack `qctx` is unwound while workers still use it. On a worker thread: the exception escapes the task, so `std::terminate`. | R1 | Build the task without std::bind: use a trivially copyable lambda `[ctx, qctx](entry &t){...}` (16 bytes, stored in place, as btree.c:10437 does), NULL-check the result, and on NULL set has_error and roll back in_flight/the dequeued runs. Alternatively preallocate pool_size tasks with `delete_on_retire=false` before the dispatch loop. |
| C-02 | btree_sort.c:119-127 (macro BTSORT_EXECUTE_PARALLEL); uses at 1215 (btree_sort) and 4732 (btsort_px_construct_index_leaf) | btree_sort / btsort_px_construct_index_leaf | `new callable_task(wm, std::bind(function, _1, &px_sort_param[i]))` in a loop, then push_task | bad_alloc (std::bind object is not trivially copyable, so it is heap-stored; deque enqueue); unchecked NULL from noexcept new, so push_task(NULL) crashes | Workers are reserved; tasks 0..i-1 are already running against `px_sort_param` (malloc) and the stack `px_mtx`/`complete_cond`. At 1215: the no-logging build registration (logpb_no_logging_index_build_begin, which gates online backup) and the class lock are held. At 4732: the shard workers block in `bt_load_provider_claim_page` (btree_load.c:3302) on `provider->cond_worker` waiting for the leader's `bt_load_provider_service_loop`, which never runs. | No catch. Unwinding frees the stack and skips BTSORT_WAIT_PARALLEL, so running workers hit a use-after-free, or (4732) wait forever. The reserved workers and the backup gate are never released. | R1 | Same as C-01: replace std::bind with a one-pointer lambda (in-place std::function), check for NULL, and on failure stop dispatching, record the error, and still run the WAIT for the tasks already pushed (as btree_capacity_run_workers 10437-10447 already does). |
| C-03 | external_sort.c:4147 (sort_listfile), 8063 (sort_merge_run_for_parallel); macro query/parallel/px_sort.h:41-50 | sort_listfile / sort_merge_run_for_parallel | SORT_EXECUTE_PARALLEL: same `new callable_task(std::bind(...))` loop as C-02 | bad_alloc; unchecked NULL | Partially dispatched worker tasks reference `px_sort_param` and the stack mutex/cond used by SORT_WAIT_PARALLEL. Workers are reserved. | No catch. Unwinding skips SORT_WAIT_PARALLEL, causing use-after-free or hang, and leaks the worker reservation and the temp files. | R1 | Fix the macro once in px_sort.h (query group owns the header; the call sites are here): lambda in place of bind, NULL check, and wait for the already-pushed tasks on the error path. |
| C-04 | btree_load.c:7982 (thread_create_worker_pool), 8071-8072 (`load_task.reset(new index_builder_loader_task(...))`), 8073 → btree.c:42403 (`m_keys_oids.emplace_back()` in btree_insert_list::add_key), 8077 and 8101 (push_task) | online_index_builder (and btree_insert_list::add_key) | worker-pool creation (`new Res` in the thread_manager.hpp template, so throwing; the pool ctor allocates vectors and std::thread); noexcept new **without a NULL check**, so the next line `load_task->add_key` dereferences NULL; vector::emplace_back of key_oid; deque enqueue in push_task (common here: 16 workers, and batch tasks queue whenever all are busy) | bad_alloc, length_error; NULL deref (crash) on OOM | The "online-index" worker pool is executing earlier batches that reference the stack `load_context`, `num_keys/num_oids/num_nulls` atomics, and the class OID. The heap scan cache and attrinfo are open. The caller xbtree_load_online_index must promote the class lock to SCH_M "regardless of return code" (7832-7834). | No catch. Unwinding destroys `load_context` while pool workers still use it (use-after-free). `destroy_worker_pool` is skipped. In xbtree_load_online_index the mandatory SCH_M promotion and the restore of the wait/interrupt settings are skipped, which the code comments say dooms the abort. | R1 | NULL-check `new index_builder_loader_task`. Wrap the loop body in one try/catch that sets `ret = ER_OUT_OF_VIRTUAL_MEMORY` and `break`s, so the existing wait/destroy path runs. Have `add_key` report failure, for example `m_keys_oids.reserve()` up to the IB_TASK_MEMSIZE estimate at task creation, and catch locally. |
| C-05 | btree_load.c:8253 → btree.c:42488-42491 (`m_sorted_keys_oids.push_back` in btree_insert_list::prepare_list) | index_builder_loader_task::execute (cubthread worker) | vector::push_back growth (one pointer per batched key; the batch is up to PRM_ID_IB_TASK_MEMSIZE) | bad_alloc | Worker task entry. The throw happens before any latch is taken (btree_online_index_list_dispatcher runs after it), but the throw is in a thread entry. | No catch in execute or in the cubthread worker, so std::terminate of cub_server. Even if a catch existed, `m_tasks_executed` would not be incremented, and the builder loop 8106-8127 would spin until interrupted. | R1 | `m_sorted_keys_oids.reserve(m_keys_oids.size())` inside a try/catch at the top of execute(). On failure set `m_load_context.m_has_error = true` and `m_tasks_executed++`, then return. |
| C-06 | btree_load.c:2802 | bt_load_log_page (no-logging shard put, write-through flush) | `er_stack_push()` → std::stack<er_message>::emplace (allocates a deque node on every push) | bad_alloc | **page_ptr is fixed and WRITE-latched** (pgbuf_unfix at 2810). The caller is a parallel shard worker (btsort_put_result_index_leaf) or the leader. | No catch. Page fix and latch leak. On a worker thread the exception escapes the task, so std::terminate. | R1 | Make `er_stack_push` itself non-throwing (catch in error_manager.c and fall back to "no push", or preallocate the stack depth per thread context). That one fix covers every caller. Locally: push before pgbuf_fix, or log the flush error without push/pop. |
| C-07 | btree_load.c:7844 | xbtree_load_online_index | `er_stack_push()` (as in C-06) | bad_alloc | Online build finished, the class lock is not yet promoted, `xlogtb_reset_wait_msecs(LK_INFINITE_WAIT)` and `logtb_set_check_interrupt(false)` are already applied, and the scan cache may still be open on the error path. | No catch. The mandatory SCH_M promotion loop (7846-7880) is skipped, and the transaction's wait/interrupt settings stay altered. | R1 | Same systemic fix as C-06 (non-throwing er_stack_push). Locally, the push is used only to preserve `ret`'s error; save the error with a non-allocating copy instead. |
| C-08 | btree.c:10447 (also 10437) | btree_capacity_run_workers | `wm->push_task(task)` → cubthread `execute_task` → `m_task_queue.push_back` (std::deque) when no worker is free or the pool is stopping. The `new callable_task` at 10437 is itself OK: noexcept, NULL-checked, and the one-pointer lambda is stored in place. | bad_alloc (low probability: workers are reserved). In ASan builds `new` at 10437 throws instead of returning NULL. | **Root page READ-latched** by btree_index_capacity_parallel (released at 10720). Earlier tasks are running against the stack atomics `failed/fail_errid/next_child` and the `accums`/`worker_args` allocated by db_private_alloc. | No catch. Root latch leak, use-after-free of the stack atomics in running workers, and wm->wait_workers is skipped. | R1 | Prefer a cubthread-level fix: `execute_task` should not allocate on the submit path (preallocated ring per core, or catch → retire the task and report). Locally: catch around push_task, then `break` to wait_workers (the code already treats a partial push as valid). |
| C-09 | btree_sort.c:2050, 2095, 2097, 2114 | btsort_start_parallelism | `std::vector<ftab_set>(parallel_num)`; `ftab_set::convert` → `resize(nsects)`; `split` → vector + push_back + vector range copy; copy-assign into ftab_sets; `ftab_sets->push_back` into a malloc+placement-new vector | bad_alloc, length_error | No page fix, latch or sysop. Workers are reserved (`px_worker_manager`), the no-logging build registration is held (SERVER_MODE), and `collector.partsect_ftab` (db_private) leaks if convert throws. | Returns int; no catch. The exception escapes through btree_sort → xbtree_load_index. Reserved workers and the backup gate leak (borderline R1). | R2 | Wrap the body in try/catch(const std::bad_alloc&) → er_set ER_OUT_OF_VIRTUAL_MEMORY. Free `collector.partsect_ftab` on all paths. The cleanup path of btree_sort already releases the workers once an error code is returned. |
| C-10 | btree_sort.c:5098 | btsort_get_num_data_sectors | `er_stack_push()` | bad_alloc | None. The push happens before heap_ovf_find_vfid fixes the header. | Returns int; no catch. | R2 | Systemic er_stack_push fix (C-06). |
| C-11 | btree_unique.cpp:171, 178, 203, 236, 243 | multi_index_unique_stats::add_index_stats / add_empty / get_stats_of / operator+= / copy_to | `std::map::operator[]` (node insert), map copy-assign | bad_alloc | The file itself holds nothing. The callers are in other groups: locator_sr.c:10639/11312 (get_stats_of during index insert/delete), heap_file.c:7980 (add_empty right after a throwing-mode `new multi_index_unique_stats`), query_executor.c qexec_update_btree_unique_stats_info, log_tran_table.c:7616 (tdes copy_to). Those groups must judge whether a page/lock is held. | No catch anywhere in this component, and it has no error-code API. Note: btree_unique.cpp deliberately does NOT include memory_wrapper.hpp (the `#if 0` at 32-38). | R2 | Give the component an error-returning entry: `int add_index_stats(...)`, and pre-insert all BTIDs with add_empty when the scan cache starts (heap_file.c already does this), then use `find()` instead of `operator[]` on hot paths so that no node is allocated under a latch. Catch inside copy_to. |
| C-12 | btree_unique.cpp:152, 207-221 | btree_unique_stats::to_string / multi_index_unique_stats::to_string | string_buffer formatting (extensible_block growth) | bad_alloc | Debug/log output only | No catch | R3 | Leave, or catch in the logging caller. |
| C-13 | system_catalog.c:2622 | catalog_initialize | `catalog_Hashmap.init` → lockfree::hashmap::init_as_new → `m_freelist = new freelist_type(...)` (base/lockfree_hashmap.hpp:276; header text, so throwing new), and the freelist ctor does `new tran::table`. Runtime `find_or_insert` (2383, 5913) is OK: freelist blocks use `new (std::nothrow)` (lockfree_freelist.hpp:207), and catalog_entry is a C struct. | bad_alloc | Server boot | Escapes boot_restart_server (abort at boot) | R3 | Leave as is (boot), or make the lockfree hashmap init use `new (std::nothrow)` and return ER_OUT_OF_VIRTUAL_MEMORY. |

## C. Existing try/catch / noexcept inventory

- **No try, catch, throw or noexcept in any of the 19 files.** All grep hits are in comments.
- Non-throwing designs already present (these count as OK):
  - btree.c:10411-10447 `btree_capacity_run_workers`: uses plain `db_private_alloc` arrays instead of std::vector
    (comment at 10411-10413). The `callable_task` is built from a trivially copyable one-pointer lambda, so
    std::function stores it in place (comment at 10433-10435). The noexcept `new` result is NULL-checked (10440),
    and a partial push is handled. This is the reference pattern for C-01, C-02 and C-03.
  - btree_load.c:3341-3348, 3378-3408 `bt_load_provider_open`: `new BT_LOAD_PROVIDER()` and
    `new cuberr::er_message(...)` are NULL-checked. The comment at 3344 relies on the SERVER_MODE noexcept new. Both
    constructors are noexcept (atomics/PODs; er_message ctor at error_context.cpp:51-64 does not allocate). Caveat:
    this runs inside the open file sysop of btsort_px_construct_index_leaf (log_sysop_start at 4665), so in an ASan
    SERVER build an OOM would throw out of an open sysop. SA/CS never reach it, because the code is SERVER_MODE only.
  - external_sort.c:8426/8493/8520/8568 and btree_sort.c:2110: `db_private_alloc`/`malloc` + `placement_new`
    of types whose ctors cannot throw (atomics, PODs, an empty std::vector).
  - system_catalog.c lockfree freelist: `new (std::nothrow)` (in base/, cross-module).
  - `cuberr::er_message::swap` (used at btree_load.c:3453/3512, external_sort.c:4375/8006/8385,
    btree_sort.c:2368) only uses memcpy and pointer swaps; it does not allocate.

## D. Patterns & notable observations

1. **The `std::bind` → `std::function` → throwing operator new pattern is the dominant R1 cause in this group**
   (C-01, C-02, C-03). Every parallel dispatch in btree_sort.c, external_sort.c and query/parallel/px_sort.h uses
   `new callable_task(..., std::bind(...))`. The bound object is heap-stored and allocated through the THROWING
   global operator new in every build, while the outer `new` (noexcept in SERVER_MODE) returns NULL without a check.
   btree.c:10437 already shows the fix: a one-pointer lambda plus a NULL check. A small helper such as
   `px_dispatch(wm, fn, arg) -> int` would fix all 5 sites at once.
2. A partial dispatch is worse than a plain leak. Once tasks 0..i-1 are pushed, any exception before the WAIT
   macro unwinds stack state (mutex/cond, atomics, qctx, load_context) that running workers still use. That is a
   use-after-free or a permanent hang. So the fix must "always wait for what was pushed", not only catch.
3. **`er_stack_push()` always allocates** (deque of ~320-byte er_message, so one node per push). It is used under
   a page latch (C-06), before a mandatory lock promotion (C-07), and in plain paths (C-10). The best fix is one
   catch, or a preallocated depth, inside `context::push_error_stack`. That removes this class of risk from the
   whole engine, not just this group.
4. **cubthread `push_task` can throw** (std::deque enqueue in core_impl::execute_task). This affects every
   parallel dispatch here (C-04, C-08 and the C-01, C-02, C-03 sites). A non-allocating submit path in cubthread is
   a single boundary fix.
5. **Worker task bodies are unprotected thread entries.** cubthread does not catch around `execute()`, so any
   throw inside index_builder_loader_task::execute, btsort_*_execute, sort_merge_nruns_queue_cb or
   btree_capacity_parallel_worker becomes `std::terminate`. One catch-all in
   `cubthread::worker_pool::...::execute_current_task` (or in `callable_task::execute`) that sets an error flag and
   still calls `retire()` would turn a crash into an error.
6. The online index builder (btree_load.c:7954-8132 and btree_insert_list in btree.c:42400-42501) is the only
   real "C++ island" in this group with STL containers on a hot path. Its boundary is `online_index_builder`, which
   returns int, and one try/catch there would turn the main-thread sites into ER_OUT_OF_VIRTUAL_MEMORY. It also has
   a plain NULL-deref bug: `new index_builder_loader_task` is not NULL-checked (8071-8073).
7. Preallocation is better than a catch for `btree_insert_list::prepare_list`: reserve `m_sorted_keys_oids` (and
   `m_keys_oids` up to the batch size) on the main thread when the task is created, so the worker never allocates.
8. **The B-tree core is clean.** The btree insert/delete/search, SMO, vacuum (`btree_vacuum_*`), recovery
   (`btree_rv_*`, 0 hits) and unique-statistics paths in btree.c use only C allocation (db_private_alloc,
   mht-based `logtb_tran_update_unique_stats`). `btree_unique_stats` in btree.c (32926, 36551) is a POD-like value
   type and does not allocate.
9. btree_unique.cpp `multi_index_unique_stats` is a std::map wrapper with no error-code API and no catch (C-11).
   Its risk depends on callers in the transaction, heap and query groups (locator_sr.c get_stats_of during index
   maintenance, which may run with heap/btree pages fixed). Those groups should check, because `operator[]` inserts.
10. ftab_set (ftab_set.hpp, included here) is a header-only std::vector wrapper. The vector is constructed into
    malloc'd memory with placement_new and destroyed by hand (btree_sort.c:1398-1401). Its allocations happen only in
    btsort_start_parallelism (C-09), so one catch there covers it.
11. Debug builds only: `thread_entry::push_resource_tracks` and the pgbuf/alloc trackers use `std::forward_list` and
    `std::map` (base/resource_tracker.hpp:148, 400). Every pgbuf_fix in a debug build can therefore throw while
    other pages are latched. This is not counted per site.
12. statistics_sr.c, statistics_ndv.c, statistics_cl.c, catalog_class.c, compactdb_sr.c, extendible_hash.c,
    btree_lock.cpp, btree_sort_merge.cpp and btree_sort_radix.cpp contain no throw-capable constructs. In radix,
    std::sort and std::array do not allocate.

## E. Machine-readable footer

```json
{"group": "C-btree-sort-catalog", "files": 19, "findings": {"R1": 8, "R2": 3, "R3": 2, "R4": 0}, "try_catch": 0, "noexcept": 0}
```
