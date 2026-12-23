# Coverage of the Opus review of CUBRID/cubrid PR #9330

Model: Claude Opus 5.6 (high effort, Claude Code v2.1.357)

Companion to [the review](pr-9330-review-opus.md), where the finding IDs are explained.

Base and merge base `a20ed83b8e2cc0c656cc2a355afce88351aea34d`, head `d47f115a0532ed78a75f7c3da1775c569343b7fb`. All 93 changed paths are listed. The coordinator also read most of the diff.

"No confirmed defect" means none was found in the scope below. It is not proof of correctness.

## Reviewers

| Role | Model | Status |
|---|---|---|
| Systems | Opus | complete |
| Concurrency | Opus | partial, gaps below |
| Storage, memory, performance | Opus | partial: debug head build only, no base |
| Recovery | Sonnet | complete, residuals below |
| HA and query execution | Opus | complete, gaps below |

## Shared challenge questions

| Question | Reviewers | Result |
|---|---|---|
| Q1: can a refused statement succeed with a wrong value, store one, or poison a cache? | Recovery (Sonnet), HA/query (Opus) | Both: no such case for SQL. HA/query found the crash HQ-1 instead. My own test: 1,009 completed statements, 0 wrong. |
| Q2: can memory be used after free, freed twice or owned by two threads across worker, query and plan-cache boundaries? | Systems (Opus), Concurrency (Opus) | Both: no counterexample. Both seats used the same model, so diversity is reduced. |

## Changed paths

The reviewer column shows which assigned area matches the path. The finding column is the adjudicated result.

| Path | Reviewer | Main invariant | Result |
|---|---|---|---|
| `cs/CMakeLists.txt` | systems | build membership matches added and removed files | no confirmed defect |
| `cubrid/CMakeLists.txt` | systems | build membership matches added and removed files | no confirmed defect |
| `sa/CMakeLists.txt` | systems | build membership matches added and removed files | no confirmed defect |
| `src/base/AGENTS.md` | systems | documentation matches the code | no confirmed defect |
| `src/base/cgroup.cpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/cgroup.hpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/fixed_alloc.c` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/fixed_size_allocator.hpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/lockfree_hashmap.hpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_alloc.c` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_alloc.h` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_hash.c` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_monitor_sr.cpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_private_allocator.cpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/memory_private_allocator.hpp` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/runtime_memory.c` | systems, concurrency | no lost, doubly owned or early-freed memory; limit actions are correct | F1, F2, F3, F4 |
| `src/base/runtime_memory.h` | systems, concurrency | no lost, doubly owned or early-freed memory; limit actions are correct | no confirmed defect |
| `src/base/system_parameter.c` | systems | allocation pairing and parameter handling | S1 |
| `src/base/system_parameter.h` | systems | allocation pairing and parameter handling | no confirmed defect |
| `src/base/work_memory.c` | concurrency, storage | grants are bounded and returned | F3, S1 |
| `src/base/work_memory.h` | concurrency, storage | grants are bounded and returned | no confirmed defect |
| `src/communication/network_interface_sr.cpp` | concurrency | session accounting, kill and eligibility | no confirmed defect |
| `src/compat/db_json_allocator.cpp` | systems | a refusal is not returned to rapidjson | no confirmed defect |
| `src/connection/connection_sr.c` | concurrency | session accounting, kill and eligibility | no confirmed defect |
| `src/connection/connection_sr.h` | concurrency | session accounting, kill and eligibility | no confirmed defect |
| `src/object/object_domain.c` | ha-query | same values and types as base | no confirmed defect |
| `src/object/object_primitive.c` | ha-query | same values and types as base | no confirmed defect |
| `src/object/set_object.c` | ha-query | same values and types as base | no confirmed defect |
| `src/optimizer/histogram/histogram_sampler_sr.cpp` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/expr_compile.c` | ha-query | same values and types as base | no confirmed defect |
| `src/query/expr_compile.h` | ha-query | same values and types as base | no confirmed defect |
| `src/query/fetch.c` | ha-query | same values and types as base | no confirmed defect |
| `src/query/list_file.c` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/memoize.cpp` | storage, ha-query | same rows with less memory; no leaks | no confirmed defect |
| `src/query/memoize.hpp` | storage, ha-query | same rows with less memory; no leaks | no confirmed defect |
| `src/query/parallel/px_merge_join/px_merge_join.cpp` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/parallel/px_query_execute/px_query_executor.cpp` | concurrency, recovery, ha-query | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_query_execute/px_query_executor.hpp` | concurrency, recovery, ha-query | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_query_execute/px_query_task.cpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_query_execute/px_query_task.hpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan.cpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_input_handler_list.cpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_pre_execution_info.cpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_result_handler.cpp` | storage | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_result_handler.hpp` | storage | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_task.cpp` | concurrency, ha-query | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_scan/px_scan_task.hpp` | concurrency, ha-query | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_task_manager.cpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/parallel/px_task_manager.hpp` | concurrency | results outlive the worker heap | no confirmed defect |
| `src/query/query_aggregate.cpp` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/query_aggregate.hpp` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/query_evaluator.c` | ha-query | same values and types as base | no confirmed defect |
| `src/query/query_executor.c` | recovery, ha-query | refusal ends the statement in -3 | no confirmed defect |
| `src/query/query_hash_join.c` | storage | same rows with less memory; no leaks | ST-1 |
| `src/query/query_hash_join.h` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/query_hash_scan.c` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/query_hash_scan.h` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/query_manager.c` | concurrency, ha-query | refusal ends the statement in -3 | no confirmed defect |
| `src/query/query_manager.h` | concurrency, ha-query | refusal ends the statement in -3 | no confirmed defect |
| `src/query/query_opfunc.c` | ha-query | same values and types as base | no confirmed defect |
| `src/query/query_opfunc.h` | ha-query | same values and types as base | no confirmed defect |
| `src/query/scan_manager.c` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/scan_manager.h` | storage | same rows with less memory; no leaks | no confirmed defect |
| `src/query/stream_to_xasl.c` | ha-query | plan memory lifetime; refused unpack | HQ-1 |
| `src/query/string_opfunc.c` | ha-query | same values and types as base | no confirmed defect |
| `src/query/subquery_cache.c` | storage, ha-query | same rows with less memory; no leaks | no confirmed defect |
| `src/query/subquery_cache.h` | storage, ha-query | same rows with less memory; no leaks | no confirmed defect |
| `src/query/xasl_cache.c` | concurrency, ha-query | plan memory lifetime; refused unpack | U-4 |
| `src/query/xasl_cache.h` | concurrency, ha-query | plan memory lifetime; refused unpack | no confirmed defect |
| `src/session/session.c` | concurrency, ha-query | session accounting, kill and eligibility | HQ-2 |
| `src/session/session.h` | concurrency, ha-query | session accounting, kill and eligibility | no confirmed defect |
| `src/sp/pl_signature.cpp` | ha-query | same values and types as base | no confirmed defect |
| `src/sp/pl_signature.hpp` | ha-query | same values and types as base | no confirmed defect |
| `src/storage/btree_sort.c` | storage, recovery | same rows with less memory; no leaks | U-5 |
| `src/storage/external_sort.c` | storage, recovery | same rows with less memory; no leaks | U-6 |
| `src/storage/heap_file.c` | storage, recovery | no new failure path in logging or page work | no confirmed defect |
| `src/storage/page_buffer.c` | storage, recovery | no new failure path in logging or page work | no confirmed defect |
| `src/storage/page_buffer.h` | storage, recovery | no new failure path in logging or page work | no confirmed defect |
| `src/thread/critical_section_tracker.cpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/critical_section_tracker.hpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_entry.cpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_entry.hpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_entry_task.cpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_entry_task.hpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_lockfree_hash_map.hpp` | systems, concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_worker_pool_elastic.hpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/thread/thread_worker_pool_impl.hpp` | concurrency | heap clear at recycle; worker accounting | no confirmed defect |
| `src/transaction/boot_sr.c` | recovery | no new failure path in logging or page work | no confirmed defect |
| `src/transaction/locator_sr.c` | recovery | no new failure path in logging or page work | no confirmed defect |
| `src/transaction/log_tran_table.c` | recovery | no new failure path in logging or page work | no confirmed defect |
| `src/xasl/xasl_stream.cpp` | ha-query | plan memory lifetime; refused unpack | HQ-1 (callee) |
| `src/xasl/xasl_stream.hpp` | ha-query | plan memory lifetime; refused unpack | no confirmed defect |
| `src/xasl/xasl_unpack_info.hpp` | ha-query | plan memory lifetime; refused unpack | no confirmed defect |

K-1 is in `src/object/object_domain_convert.cpp`, which the PR does not change. HQ-2 also depends on the unchanged `src/transaction/boot.h`.

## Gaps

- **Builds and suites:** no Windows build, CTP SQL, medium or shell suite, CI run or testcase review.
- **Limit size:** crashes and most pressure tests used the 64M minimum. Limits of 4 GB or more were not tested under load.
- **HA:** a one-node replica was run for HQ-2. Real broker processes, log shipping and failover were not run.
- **Not probed:** holdable cursors, client reconnects, dblink, online parallel index build and loaddb with the new heap clear, AFTER triggers, forced refusals in parallel workers.
- **Performance:** no cold-cache measurement, and no head-against-base throughput test of short requests.
- **Recovery injection:** 148 of 192 query runs ended in an error, so only 44 compare a successful result.
