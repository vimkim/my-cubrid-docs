# Coverage — PR #8841 @ 959cd7b7ab (base/merge-base 7bfcaf7c8c)

| Path / invariant | Primary reviewer | Secondary | Required verification |
|---|---|---|---|
| src/storage/heap_oos.cpp `heap_oos_delete_unreferenced` (no header fix under data-page latches) | concurrency-systems (opus) | storage-verify (unit test) | source path + ctest test_oos_eager_diagnostics |
| src/storage/oos_file.cpp `oos_log_heap_reclaim_intent` (payload with NULL VFID + HFID) | concurrency-systems | recovery-ha | pack/unpack + consumers of oos_vfid |
| src/storage/oos_file.cpp `oos_resolve_intent_vfid` + new branch of `oos_rv_reclaim_on_postpone` (error paths, skip vs fail-stop, wait/interrupt restore, empty sysop) | concurrency-systems | recovery-ha | source + new unit test |
| Restart-recovery rerun of NULL-VFID intent; heap header lifetime between DML and commit (DROP/TRUNCATE/reuse) | recovery-ha (sonnet) | concurrency-systems | source path argument |
| Readers of RVOOS_RECLAIM_POSTPONE oos_vfid (dump, vacuum, postpone cache, CDC) | recovery-ha | — | grep + file:line |
| `oos_rv_dump_reclaim_intent` format change | storage-verify | — | format/arg count, static check |
| src/storage/oos_file.hpp declaration/comment | concurrency-systems | — | compile |
| unit_tests/oos/test_oos_eager_diagnostics.cpp, test_oos_reference_errors.cpp | storage-verify (sonnet) | — | build + ctest |
| Performance: header fix moved from DML to commit | storage-verify | — | code-derived argument |
| HA replication/compat | recovery-ha | — | applicability reason |
| **Shared challenge**: can the intent's postpone run while the thread holds a heap data page (sysop commit postpones)? | concurrency-systems (opus) | recovery-ha (sonnet) — independent | source enumeration of sysop-wrapped non-MVCC heap update/delete |
| Standards/spec conformance (GNU indent, function reuse, ADR-0008) | coordinator | — | diff read |

## Results

| Row | Result | Evidence level | Remaining action |
|---|---|---|---|
| heap_oos_delete_unreferenced no header fix | complete — holds | 4 (gdb nfix=0, two-thread probe, coordinator replay) | none |
| oos_log_heap_reclaim_intent payload | complete — holds | 2 | none |
| oos_resolve_intent_vfid / new branch | complete — holds; diagnostics N-2, fail-stop policy N-3 | 2–4 | optional (N-2, N-3) |
| Restart rerun / heap lifetime | complete — holds | 3 + passing crash-recovery test | optional test (N-4) |
| oos_vfid readers | complete — holds | 2 | none |
| Dump format | complete — holds | 2 (+ -Wformat build) | none |
| oos_file.hpp | complete — compiles SA/server | 4 (build) | none |
| Unit tests | complete — 74/74 pass (debug) | 4 | add latch-cycle regression test (N-4) |
| Performance | complete — no amplification (code-derived) | 2 | none |
| HA/compat | complete — not applicable | 2 | none |
| Shared challenge | complete — both seats: no with logging on; exception under hidden no_logging (N-1) | 3 (+4 for DML side) | optional comment fix (N-1) |
| Standards/spec | complete — GNU indent-safe C++ in .cpp files; function reuse: new function wraps existing pack/append; matches ADR-0008 postpone model | 2 | none |

