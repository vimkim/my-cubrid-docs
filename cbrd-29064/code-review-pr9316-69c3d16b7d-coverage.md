# Coverage: CUBRID/cubrid#9316 at 69c3d16b7dbb36dc090ec607c7fffbe204ecd265

Merge base 3d41155f12ea968a2e2ff547ff21ad1d1be7dd56. Changed paths: 1 (`src/query/execute_schema.c`), with a patch byte-identical to the one reviewed at `d0af3700dd` ([code-review-pr9316-coverage.md](code-review-pr9316-coverage.md)). TC PR: CUBRID/cubrid-testcases#5182 @ ca2feecf49 (2 files, unchanged).

| Path / hunk | Invariant | Owner at this head | Evidence at this head | Result | Remaining action |
|---|---|---|---|---|---|
| `execute_schema.c` `do_alter` L2117-2125 (PT_CHANGE_ATTR removed from the pre-drop) | Every MODIFY/CHANGE histogram the base dropped and that is still needed gets dropped later | coordinator (carried from semantics/txn, shared Q1) | Probes p1, p2, p4, p6 replayed on head and base | **F1** still reproduces | Fix; delta review |
| `do_alter_clause_change_attribute` L12399-12427 (drop block, names, AU, error policy) | Drop by the stored name; AU paired; errors fail the ALTER and roll back | coordinator (carried from txn) | p4 (two-clause rollback), TC Cases 12-13, p7 replayed | F1 (names); m1 (cache, reproduced); m2 (race, source only; confirmed again by delta-ha); AU and rollback cleared | Fix F1 |
| `is_att_change_histogram_neutral` L15439-15471 | Neutral only when name, domain and stored values stay the same | coordinator (carried from semantics) | p1, p2, TC Cases 2-10 replayed | Cleared | none |
| Forward declaration L362 | compiles | coordinator | head and base builds pass; static check clean | Cleared | none |
| Partitions / subclasses | Histogram drop scope | coordinator | p1, p2 replayed | P-2 pre-existing; subclass cleared | separate issue (optional) |
| HA after develop's CBRD-27508 writeset parallel apply | No master/slave divergence; histogram deletes not row-replicated | delta-ha (sonnet) | Source L3; coordinator spot check of `execute_statement.c:4155-4168`, `replication.c:426-436` | Cleared by source; not executed | none (not material) |
| Histogram reader/builder changes from develop (CBRD-29028) | A kept stale histogram is not mitigated or worsened | coordinator | Diff read; p6 numbers equal the previous run | No effect on the drop path | none |
| Concurrency (class X lock before drop, race) | No new deadlock or lock-order change | carried from txn | Source L2-3 | m2 (P3, source only) | optional |
| Storage/performance | n/a: no page, I/O or format change | — | — | Not applicable | — |
| TC `cbrd_29064.sql` / `.answer` | Rulebook; labels and Coverage; bug path; placement; premises | coordinator | checker PASS; head/base runs replayed | **TC-1** (Case 9 parameter premise); missing case-only CHANGE case (tied to F1) | Fix with F1 |
| Private TC PR #5928 | — | — | 0 changed files | Not reviewed | — |

Independent challenge: the shared question Q1 from the previous review was settled by execution, and its evidence was replayed at this head. No new shared question was needed, because the only new risk area (HA) had a single owner and no conflicting view.
