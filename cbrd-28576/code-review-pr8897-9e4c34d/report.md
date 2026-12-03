# Code review: CUBRID/cubrid#8897 at `9e4c34d1cc6e` — per-thread deferred free lists (CBRD-28576)

- **Goal:** review the engine change and its testcase pair (CUBRID/cubrid-testcases-private-ex#5366, reported separately in [../code-review-tc-pr5366-604cd96/report.md](../code-review-tc-pr5366-604cd96/report.md)) for verified defects. Check thread lifetime, list cleanup (leak or double free), concurrency, and the MULTI_CONN path.
- **Result:** no confirmed findings. The change is correct for the MULTI_CONN client library, and the paired TC tells base from head on a real build: base NOK 2 of 2 runs, head OK 2 of 2.
- **Verdict:** `no-confirmed-findings`. **Follow-up review required:** no.
- **Date:** 2026-12-03 (Asia/Seoul). Reviewer: Claude Opus 5.5 (coordinator). Independent challenger: Claude Sonnet 5.5.
- **Correction (2026-12-03):** the first version said CUBRID/cubrid#8052 was closed without merging. That came from the PR #8897 description and was not checked. #8052 is OPEN (head `ba46f59afb6b`) and not yet merged into develop. S7, Verification, Coverage, and [coverage.md](coverage.md) now mark HA as "recheck needed when #8052 merges" instead of "not applicable". The verdict is unchanged.

## Snapshot

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid#8897](https://github.com/CUBRID/cubrid/pull/8897), author hornetmj, `develop` ← `CBRD-28576-deferred-free-tl` |
| Base = merge base | `09a34bf50ca317cba348ee11144a18094b6ddddf` |
| Head | `9e4c34d1cc6e8edde2979c372040a94436624394` |
| Comparison | `git diff 09a34bf50ca317cba348ee11144a18094b6ddddf 9e4c34d1cc6e8edde2979c372040a94436624394` (patch sha256 `dbb93b9b…2ebf`) |
| Changed paths | `src/object/work_space.c` (+8/−5), `src/transaction/transaction_cl.c` (+1/−1, comment only) |
| Issue | CBRD-28576, Correct Error; follows CBRD-27547 (#8229), which added the deferred free |

## What changed

CBRD-27547 added a deferred free. During a server-down abort, `tran_abort_only_client(true)` keeps the memory of decached objects on two lists until `ws_final()`, because the unwinding callers still hold pointers into those objects. The flag `ws_Defer_free` and the lists `ws_Deferred_instances` and `ws_Deferred_classes` were process-wide `static`s. In the MULTI_CONN client (`libcubridcs_mc`), every other piece of workspace state is per thread (`CUB_THREAD_LOCAL`). Examples are `ws_Mop_table` at [work_space.c:81](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/work_space.c#L81) and `Classname_cache` at :161. So sub-client threads shared the three variables without a lock.

The PR declares them `static CUB_THREAD_LOCAL` ([work_space.c:136-140](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/work_space.c#L136-L140)). `CUB_THREAD_LOCAL` expands to `__thread` only for `CS_MODE && MULTI_CONN_TO_A_SERVER` ([db_multi_threads_connections.h:54-61](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/compat/db_multi_threads_connections.h#L54-L61)). The server, SA, and the single-connection `libcubridcs` builds compile the same code as before. The symbol tables confirm it: in the head `libcubridcs_mc.so` the three symbols are `TLS`, while a library built from the base source has them as `OBJECT` (see Verification). The `transaction_cl.c` change and the `ws_final()` change are comments only.

## Safety facts and effects outside the diff

| # | Fact that makes the change safe | Pinned evidence | Level |
| --- | --- | --- | --- |
| S1 | Every write and read of the three variables runs on the thread that owns the workspace being decached. `ws_set_defer_free` is called only from `tran_abort_only_client` ([transaction_cl.c:647,650](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/transaction/transaction_cl.c#L647-L650)). `ws_defer_free` adds a node while the calling thread decaches its own MOP table. Draining happens only in `ws_free_deferred_objects` (from `ws_final`) and in `ws_free_deferred_instances(class_)` (from `ws_free_class_memory`). | [work_space.c:2834-2960](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/work_space.c#L2834-L2960) | 3 |
| S2 | The server-down abort runs on the thread whose request failed. `set_server_error` ([network_cl.c](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/communication/network_cl.c)) leads to `boot_server_die_or_changed`, which calls `tran_abort_only_client(true)`. For a sub-client, that path then closes only its own connection (`net_client_sub_final(true)`). | [boot_cl.c:1801-1830](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/transaction/boot_cl.c#L1801-L1830) | 3 |
| S3 | A sub-client drains its own lists on its own thread, at a point where no caller holds the objects. The chain is `db_shutdown_sub` → `boot_shutdown_client_sub` → `boot_finalize_client_sub` → `ws_final(true)`. It runs after `tr_final`, `au_final`, `sm_final`, `method_callback_final`, and `db_final_client_query_result`. Inside `ws_final`, the drain comes before the MOP table and the area finalizers. `db_restart_sub` also calls `db_shutdown_sub` first when the thread still holds a sub-client ([db_admin.c:1190-1197](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/compat/db_admin.c#L1190-L1197)). | [boot_cl.c:1546-1588](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/transaction/boot_cl.c#L1546-L1588), [work_space.c:2468-2490](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/work_space.c#L2468-L2490) | 3 |
| S4 | Allocator pairing now holds. `db_ws_alloc`/`db_ws_free` choose the allocator by `pthread_self()`: the thread that owns the heap uses the unlocked lea mspace, and every sub-client thread uses malloc/free (`db_set_use_utility_thread(true)` at [db_admin.c:1188](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/compat/db_admin.c#L1188); [quick_fit.c:45-46, 104-110, 236-246](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/quick_fit.c#L236-L246)). With per-thread lists, an object is freed by the thread that allocated it. Before the fix, a sub-client thread could `free()` a lea-heap object that the main thread had deferred, and the main thread could `hl_lea_free` a malloc'd one. That is a second way the old shared list could corrupt memory, besides the unlocked push and pop. | quick_fit.c, lea_heap.c, malloc_2_8_3.c (`USE_LOCKS` 0) | 3 |
| S5 | Instances are freed before their classes on the same thread. `ws_free_class_memory` first drains the deferred instances of the same class, and `ws_free_deferred_objects` frees instances before classes. | [work_space.c:2914-2958](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/object/work_space.c#L2914-L2958) | 2 |
| S6 | `area_alloc`/`area_free`, which `obj_free_memory` and `classobj_free_class` reach, are mutex-protected in MULTI_CONN builds (`area_mutex`). | [area_alloc.c:67-73, 412-451](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/base/area_alloc.c#L67-L73) | 2 |
| S7 | Nothing on disk, in the log, in the protocol, or in HA records changes. The single-connection builds are unchanged. No develop binary links `libcubridcs_mc` today. Parallel applylogdb ([#8052](https://github.com/CUBRID/cubrid/pull/8052), where the crash was first seen) is OPEN as of 2026-12-03 (head `ba46f59afb6b`) and not yet merged into develop. Its `util_get_library_name` loads `libcubridcs_mc` for `applylogdb` on Linux, so once it merges, this fix covers its parallel apply workers (sub-clients). **HA: recheck needed when #8052 merges**, for example the slave kill and applylogdb SIGTERM scenario with this commit applied. | diff, PR body, #8052 diff at `ba46f59afb6b` | 2 |

### Rejected hypotheses

- **The flag stays `true` on a thread.** It is set and reset in one function with no early exit in between ([transaction_cl.c:647-650](https://github.com/CUBRID/cubrid/blob/9e4c34d1cc6e8edde2979c372040a94436624394/src/transaction/transaction_cl.c#L647-L650)). With TLS, another thread can no longer clear it in the middle of this thread's abort (failure F3 in the PR). Rejected.
- **Double free through two drains.** Nodes are unlinked before they are freed, and only the owner thread can reach its own lists. Rejected.
- **TLS declaration problems.** Constant initializers (`false`, `NULL`) on `__thread` are valid in C and C++, and work_space.c already has the same form at :81, :88, :161, :168. Static TLS size in the `dlopen`ed library grows by 17 bytes. Rejected.
- **The main client needs nodes that now live in another thread's TLS.** `db_restart` records the main client thread. Main restart and shutdown are blocked while sub-clients are registered, so the main thread never drains sub-client nodes, and the reverse does not happen either (independent challenger, (d)). Rejected.

### Informational (not defects of this change)

- A thread that ends without `db_shutdown_sub`, or a main client that restarts from a different thread, leaves its deferred lists undrained until the process exits. This is a bounded leak with no corruption. All of that thread's other TLS workspace state leaks the same way, it is outside the `db_restart_sub` contract, and the PR body states it.
- Other process-wide state in MULTI_CONN, such as `ws_Error_ignore_list`, `ws_Error_ignore_count`, and `ws_Heap_id`, existed before this PR, and the PR body lists it as out of scope.

## Verification

| Check | Command or source | Result |
| --- | --- | --- |
| Head build (debug_gcc) | `just configure-build-and-install` in the review worktree | The first attempt failed only in `unit_tests/oos/test_oos_{real_,}vacuum_server.cpp`: `heap_alloc_new_pages` takes one argument fewer than its declaration since #8251. This is the same on base `09a34bf50` (those files are not in the diff) and is not caused by the PR. The rebuild with `-DUNIT_TEST_OOS=OFF -DUNIT_TEST_PAGE_BUFFER=OFF -DUNIT_TEST_SPAGE=OFF` passed and installed. |
| Base client library | Head build tree with only `work_space.c` taken from `09a34bf50` (the `transaction_cl.c` change is a comment). It was compiled with the `cubridcs_mc` compile command from `compile_commands.json` and relinked with the `ninja -t commands` link line. | `libcubridcs_mc.so.11.5` sha256 `327453df…` (base) and `835f7f19…` (head). `readelf -sW`: base `_ZL13ws_Defer_free` is `OBJECT`, head is `TLS`. |
| TC #5366 at `604cd9609a25`, contained native testkit, `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1`, debug | Attempts `~/tk/pr8897-{base,base2,head,head2}`. The head attempts used a copy of the head install; the base attempts used the same copy with only `libcubridcs_mc` replaced. | **base:** NOK, round 1 rc=134 `double free or corruption (fasttop)`, `shutdown_sub=0`. **base2:** NOK, round 2 rc=139 (segfault), `shutdown_sub=0`. **head:** OK, all 10 rounds, `testkit-focused.py verify` passed (total=1 success=1). **head2:** OK, verify passed. |
| Independent concurrency/lifetime review | Claude Sonnet 5.5 subagent, read-only, same pinned scope, did not see the coordinator's conclusions | (a)–(e) safe, no defect. Its only open item (the thread safety of `area_free`) is resolved by S6. |

Not run: a release build, helgrind, and the HA parallel-applylogdb scenario. The PR body reports release and helgrind results. #8052 is OPEN and not yet merged into develop, so the HA scenario has no develop build to run on; it needs a recheck when #8052 merges. The PR's CI `test_shell` failure (`cbrd_27139`) was not analyzed here. The PR body attributes it to base and develop.

## Coverage

See [coverage.md](coverage.md). All changed paths are covered. Systems, concurrency, storage, and recovery are combined in the coordinator because the functional change is three declarations. Recovery does not apply because nothing on disk or in the log changes. HA is not exercised on develop today; it needs a recheck when #8052 (OPEN, not yet merged into develop) merges and its applylogdb loads `libcubridcs_mc`. The shared question (per-thread lifetime and drain safety) was answered independently by a second model with the same result.

## Budget

Bounded mode with no explicit budget, so no hard cap was enforced. The Claude slot was shared with two other review Spaces, so fan-out was reduced: 1 coordinator and 1 independent subagent (about 23 tool calls, about 103k subagent tokens), no retries. Coordinator usage was not measured. Build and TC replay ran in the coordinator reservation: one full debug build, which had to be rerun with the OOS unit tests off, one relink of the client library, and 4 contained TC runs of 16–62 s each.
