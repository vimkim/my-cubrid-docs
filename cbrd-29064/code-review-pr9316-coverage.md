# Coverage — CUBRID/cubrid#9316 @ d0af3700dd6150fb1aaeb5353d2bb94fcf72e697

Merge base 5c72a93aeeed1fe71a15cfe12c815349552c0ae7. Changed paths: 1 (`src/query/execute_schema.c`). TC PR: CUBRID/cubrid-testcases#5182 @ ca2feecf49 (2 files).

| Path / hunk | Invariant | Primary reviewer | Second seat | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `execute_schema.c` `do_alter` L2117-2125 (PT_CHANGE_ATTR removed from the pre-drop) | Every MODIFY/CHANGE histogram the base dropped and that is still needed gets dropped later | semantics (opus) | txn (sonnet), shared Q1 | Source L3 from both; probes p1, p2, p4, p6 on head and base | **F1**: a case-only CHANGE loses the old-name drop | Fix; delta review |
| `do_alter_clause_change_attribute` L12399-12427 (drop block, names, AU, error policy) | Drop by the correct stored name; AU paired; errors fail the ALTER and roll back | txn (sonnet) | semantics (opus) | Source L2-3; probes p4 (two-clause rollback), TC Case 12/13 | F1 (names); m1 (cache); m2 (race, source only); AU and rollback cleared | Fix F1 |
| `is_att_change_histogram_neutral` L15439-15471 | Neutral only when name, domain and stored values stay the same | semantics (opus) | txn (sonnet) | Source L3 (property enumeration, `tp_domain_match` EXACT); probes p1 (collation), p2 (ENUM, DEFAULT), TC Cases 2-10 | Cleared | none |
| Forward declaration L362 | compiles as C++ | semantics | — | head and base builds pass; static check clean | Cleared | none |
| Partitions / subclasses | Histogram drop scope | semantics | txn | p1, p2 (partitions), p1 (superclass) | P-2 pre-existing; subclass cleared | separate issue (optional) |
| HA statement replay, histogram rows not replicated | No master/slave divergence | txn | — | Source L3 | Cleared by source; not executed | none (not material) |
| Concurrency (class X lock before drop, race) | No new deadlock or lock order change | txn | — | Source L2-3 | m2 (P3, source only) | optional |
| Storage/performance | n/a: no page, I/O or format change | — | — | — | Not applicable | — |
| TC `cbrd_29064.sql` / `.answer` | Rulebook; labels and Coverage; bug path; placement; premises | coordinator | checker | checker PASS; head/base runs; JIRA type/version | **TC-1** (Case 9 parameter premise); missing case-only CHANGE case (tied to F1) | Fix with F1 |
| Private TC PR #5928 | — | — | — | 0 changed files | Not reviewed | — |

Shared challenge Q1 (does any MODIFY/CHANGE path keep a stale histogram, or stop dropping one the base dropped?):

- opus answered "none".
- sonnet answered "case-only CHANGE (C2), plus the pre-existing as-typed lookup (C3)".
- Coordinator replay on the head and base builds confirmed C2 as F1 (introduced by this PR) and C3 as P-1 (pre-existing).
