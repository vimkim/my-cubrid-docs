# Coverage: CUBRID/cubrid#9040 @ `ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1` (attempt 2)

Primary scope: the delta `git diff 00bdddbcacdda69da8f566e5176abf3104e8acd6 ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1` (8 files). Files of the full PR (`e228a2a9d0..ea5ffbdf0b`, 17 files) that the delta does not touch are byte-identical to `00bdddbcac` and keep their attempt-1 coverage ([attempt 1 coverage](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28278/code-review-pr9040-00bdddb/coverage.md)). Evidence levels: L2 = source locations, L3 = complete path argument, L4 = executed against the pinned implementation.

| Path / invariant | Primary reviewer (model) | Secondary | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `oos_file.cpp` F1 fix: `er_stack_push`/`pop` in `oos_stats_flush_header_updates` and around `oos_stats_add_bestspace` (balance, scope, all callers) | reclaim-delta (opus) | tests-systems (sonnet) | L3 (both); L4 `FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy`, which fails against the 00bdddbc library and passes at head (`evidence/f1-regression-before-after.txt`) | F1 fixed | N1 (optional test precondition) |
| SHARED Q1: the walk seeded by `known_head_header` (concurrent same-chain reclaimer and slot reuse, FI head-fix timeout, crash and rerun, corrupted chain, outcome) | reclaim-delta (opus) + coordinator, independent | — | L3 from both seats (`reviewer-reclaim-delta/report.md` §2, `evidence/coordinator-q1.md`); L4 non-concurrent paths via `test_oos_reclaim` (pass) | Both: no defect, same safety facts S1–S4 | N2 (optional hardening); a concurrent interleaving is not executed (N5) |
| `oos_file.cpp` `oos_stats_record_delete` / `oos_reclaim_finish_page` now take the list by reference; direct header branch removed | reclaim-delta | tests-systems | L3 (every caller passes a vector; the pointer was never NULL at 00bdddbc) | Behavior-neutral (M5 resolved) | none |
| Outcome semantics consumed by postpone, vacuum, diagnostics | reclaim-delta | — | L3 | Unchanged | none |
| `object_representation_sr.c`: removed `has_oos_force_outline` in `or_get_old_representation` | tests-systems (sonnet) | — | L3 (only reader `heap_oos.cpp:151` uses the current representation; old representation never sets `oos_storage`) | Dead code removed, behavior-neutral | none |
| `heap_file.h`, `heap_oos.cpp` comments (M7) | tests-systems | — | L3 (callers of `reset_oos_prep` enumerated) | Accurate | N4 (nuance) |
| `unit_tests/oos/test_oos_delete_server.cpp` (F1 regression) | tests-systems | coordinator | L3 trace and lifecycle; L4 before/after | Exercises the fixed path | N1 |
| `unit_tests/oos/test_oos_reclaim.cpp` (M3: forged same-page chains, held-page stale stamp) | tests-systems | — | L3 trace; L4 pass | Reaches the intended branches | none |
| `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp` (M4, M6) | tests-systems | — | L3; L4 pass | Hit versus recompute distinguished; cleanup on every exit | N3 |
| `unit_tests/oos/test_oos_server.cpp` (`lookup_result` lifetime) | tests-systems | — | L3; L4 pass | Use-after-scope removed | none |
| Release compile variants | coordinator | — | L4: release-flag compile of `oos_file.cpp`, SA and SERVER, GCC 11.5.0, exit 0 | C2 disproved | A full release build was not run |
| Full suite | coordinator | — | L4: ctest 82/82 at head (`evidence/ctest-summary.txt`) | Pass | none |
| HA (replication, log compatibility) | coordinator | — | L2: no new or changed log record type or payload in the delta | Not applicable | none |
| Linked TC PRs (cubrid-testcases#4841, private-ex#5570) | coordinator | — | Rulebooks read; `cubrid-tc-rules-check` on both repos PASS; `changed_files=0` | No TC content and no breach | Keep open until `/cubrid-pr-merge` |

Not covered: a full release build and run, a build of the merged tree, an executed concurrent same-chain reclaim interleaving, and performance re-measurement.
