# Coverage — CUBRID/cubrid PR #8889 at 475cec71b21c883a220487aa6e1f12c5231b8695

| Path / invariant | Primary reviewer | Second owner | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/heap_oos.cpp` — `HEAP_OOS_EXPAND_STATE`, `heap_oos_parse_stubs`, `heap_oos_read_values` (vector sizing, lifetime, `bad_alloc`, payload length == stub length) | systems-storage (opus) | — | Level 3 source path argument (`oos_check_head_header` length check); debug build with no warnings in changed files; unit test pass | Cleared | None |
| `heap_oos_expansion_doesnt_fit` ≡ the base's two `S_DOESNT_FIT` branches in `heap_oos_build_record` (shared question 1) | systems-storage (opus) | concurrency-recovery-ha (sonnet) | Two independent level 4 truth-table probes (24/24 and 360/360 combinations, 0 mismatches); coordinator reran the first probe | Cleared | None |
| `heap_oos_compute_layout` / `heap_oos_build_record` — announced size and expanded bytes unchanged | systems-storage | concurrency-recovery-ha | Level 3 source argument; unit test `DoesntFitIsAnsweredBeforeAnyChunkRead` asserts `-record.length == reference.size()` and byte equality (passed) | Cleared | None |
| `heap_record_replace_oos_oids` — callers that receive `S_DOESNT_FIT` (locator fetch/lockset/fetch_all/lock_and_fetch_all, catalog) (shared question 2) | systems-storage | concurrency-recovery-ha | Level 3 caller enumeration by both reviewers, which agree | Cleared; one non-blocking pre-existing P3 observation (O-1) | Optional follow-up |
| Concurrency: retry snapshot/lock, vacuum reclaim of chains, latch order (heap page → OOS page) | concurrency-recovery-ha (sonnet) | systems-storage (latch order) | Level 3 schedules A/B/C; vacuum threshold `vacuum.c:3417`, `:1847` | Cleared | None |
| Recovery (WAL/undo/redo) | concurrency-recovery-ha | — | Level 2: read-only path; no log, pgbuf write, spage, or sysop call in the changed hunks | Not applicable (code-based) | None |
| HA / protocol / on-disk format | concurrency-recovery-ha | — | Level 2–3: `S_DOESNT_FIT` is server-internal (no client consumer in `locator_cl.c`, `src/communication`); bytes unchanged | Not applicable (code-based) | None |
| Storage / performance (success-path cost) | systems-storage | — | Level 3: one extra O(n_var) pass and two small vectors | Cleared | None |
| `unit_tests/oos/sql/test_oos_sql_visible_version.cpp` (+2 tests, 1 extended) | systems-storage | coordinator (execution) | Coordinator ran `ctest -R test_oos_sql_visible_version`: 6/6 passed; wider `test_oos_sql` set (see report) | Cleared | Base-revision failure of the new tests not reproduced (author's claim; optional) |
| Coding standards (astyle for `.cpp`, include order, STL exceptions at C boundary) | coordinator | — | `astyle` with `.github/workflows/codestyle.sh` options: 0 diff for both files; `memory_wrapper.hpp` stays last; `bad_alloc` caught in the existing `try` | Cleared | None |

Shared questions: (1) equivalence of the fit decision, (2) safety of every `S_DOESNT_FIT` consumer. Both reviewers (opus, sonnet) answered independently and reached the same result. Both also independently found O-1.
