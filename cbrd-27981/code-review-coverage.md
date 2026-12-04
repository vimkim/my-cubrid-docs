# Coverage: code review of CUBRID/cubrid#8954 (CBRD-27981)

Coverage table for [code-review.md](code-review.md). It covers the pinned comparison `64f49d205457b91858c125c99513f1e372ef15ef..2096884a17d572f13416b03a29e95679e0172c0d`, made on 2026-12-04.

## Changed paths and invariants

Evidence levels: 2 means source locations, 3 a complete path argument, 4 an executed test against the real implementation.

| Path / invariant | Primary reviewer | Other owners | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/oos_file.cpp`, `oos_read_within_page`: the continuation page is fixed through `oos_fix_page_if_oos`, and a deallocated or retyped page gives an error, not an assert | systems | concurrency-recovery | Level 4: the deallocated-page and PAGE_FTAB tests pass at the head and abort on the base library. The coordinator replayed both. | Pass | none |
| `oos_read_chunk_in_page` / `oos_check_chunk_header`: stamp, then index, then length, all before the payload copy | systems | concurrency-recovery | Level 4: the reused-slot test returns -1398 at the head and `NO_ERROR` with the foreign bytes on the base library. The coordinator replayed both. | Pass, with comment nit N2 | optional N2 |
| `oos_read_across_pages`, `oos_read`, `oos_read_many`: the link `{next_chunk_oid, next_chunk_stamp}` is passed forward, and `expected_length` is unchanged from base | systems | ha-consumers | Level 3 source argument, plus the intact 4-chunk test (scalar and grouped reads) at level 4 | Pass | none |
| `oos_stale_page_read_error` and error-state hygiene | systems | none | Level 3 | Pass. The stale `ER_SP_UNKNOWN_SLOTID` is pre-existing (N4). | optional N4 |
| `src/storage/oos_file.hpp`: comments only | ha-consumers | concurrency-recovery | Level 2: the diff contains no layout change | Pass, with wording nit N1 | optional N1 |
| `unit_tests/oos/test_oos_identity_stamp.cpp`: the 5 new tests | systems | none | Level 4: 38/38 tests pass, shuffled 5 times, and the new tests pass 30 times in a row. The negative control fails 3 of the 5 on the base library. | Pass, with coverage gaps (N3) | optional N3 |
| Reader against the reclaimer, the inserter and page deallocation: interleavings | concurrency-recovery | systems | Level 3. Schedules S-1 to S-6 cover the five possible slot states. Each intermediate state is reproduced deterministically at level 4. | Pass | none (no concurrent stress run) |
| Latch order and deadlock | concurrency-recovery | systems, ha-consumers | Level 3 | Pass | none |
| Recovery: the read path writes no log; reads after a crash part-way through a reclaim; redo and undo keep the stamps | concurrency-recovery | none | Level 3 | Pass | none |
| Callers of `oos_read` / `oos_read_many`, and the user-visible impact of -1398 | ha-consumers | concurrency-recovery | Level 3, 15-row reader table | Pass. The CDC loop (N5) is pre-existing. | note N5 in the PR description |
| HA: log, replication and on-disk format; the applier path | ha-consumers | none | Level 3 | Not affected | none |
| Performance: extra fixes per continuation chunk | systems | none | Level 2 model; no benchmark | Open question (N6), accepted in the PR and tracked by CBRD-28187 | none required |

## Shared challenge

**Question.** Can a live chain that has not been reclaimed have a link whose `next_chunk_stamp` differs from the next chunk's `identity_stamp`? Or can a continuation have a `chunk_index` or `total_data_length` that the new checks reject? In either case the PR would falsely reject valid data.

The two reviewers answered independently, on different models:

| Reviewer | Model | Answer | Evidence |
|---|---|---|---|
| concurrency-recovery | opus | No | Level 3: one writer of the link, the stored and logged image is the same value, no in-place update, recovery is redo-only on delete, and stamp values match under no-logging |
| ha-consumers | sonnet | No | Level 3: the same writer analysis, plus HA slave chains, git history of the layout, and the absence of OOS on any release branch |

The coordinator raised the evidence to level 4: the 7 existing OOS read-path suites pass at the head. Among them, `test_oos_no_logging` covers repeated stamps, `test_oos_server` covers grouped multi-chunk reads, and `test_oos_boundaries` covers exact chunk boundaries.

## Not applicable or not covered

- **HA protocol compatibility:** not applicable. The change alters no shipped or stored bytes.
- **Release build (`NDEBUG`):** not compiled. Covered by a source argument.
- **Concurrent stress of a reader against a live reclaimer:** not run. Each intermediate state is reproduced deterministically instead.
- **CDC session:** not run (N5 is pre-existing and source-only).
- **Benchmark:** not run (N6).
- **TC PRs:** `cubrid-testcases#4732` has 0 changed files. No `tc/pr-8954` PR exists in `cubrid-testcases-private-ex`. The rulebook checker passed with 0 files.
