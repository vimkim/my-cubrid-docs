# Coverage: code review of CUBRID/cubrid#8954 at head `970e7ac0ce`

Report: [code-review-970e7ac0ce.md](code-review-970e7ac0ce.md). Head `970e7ac0cef0818e9ec605588cb7d3502f773423`, merge base `64f49d205457b91858c125c99513f1e372ef15ef`, base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`.

## Changed paths

| Path / hunk group | Primary reviewer | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `oos_file.cpp`: `oos_read_chunk_in_page`, `oos_check_chunk_header`, `oos_stale_*` | systems-storage | Every check runs before the copy. Identity is checked first. No assert is reachable from a stale link. Pages are unfixed on every path. | Source level 3. DWARF sizes level 4. Debug tests pass. | Pass | None |
| `oos_file.cpp`: `oos_read_within_page`, `oos_read_across_pages` | systems-storage; concurrency-recovery | A continuation is fixed with the tolerant fix and checked against the previous link. The loop terminates. At most one latch is held. | Level 3, plus 8 `OosReadDuringReclaimTest` cases passing (level 4) | Pass | None |
| `oos_file.cpp`: `oos_read`, `oos_read_many` | systems-storage; callers-ha-tests | The head expected length is unchanged. The link is carried with its stamp. A partial group failure leaks no byte to callers. | Level 3; T8 passes | Pass | Optional: a grouped read with a shared head page and a failing continuation (P3-2) |
| `oos_file.hpp` (comments) | systems-storage | The stated contract matches the code. The no-logging qualifier is present. | Level 2 | Pass | None |
| `unit_tests/oos/test_oos_identity_stamp.cpp` | callers-ha-tests | The tests reach the bug paths through the real reclaimer hook, have no vacuous assertions and tear down cleanly. | Reading plus coordinator run, 41/41 | Pass. T7 is weaker than its comment claims (M1). | Optional M1 |
| Callers: `heap_oos.cpp`, `heap_oos_value_ref.cpp`, `heap_file.c`, CDC (`log_manager.c`), flashback | callers-ha-tests | Errors propagate, partial output is discarded, and -1398 is not treated as fatal. | Level 2–3 | Pass. CDC retry is pre-existing (N5). | None for this PR |
| HA: `log_applier.c`, `locator_sr.c` | callers-ha-tests | No shared read code. No format change. | Level 2 | Not applicable to the HA contracts | None |
| Writers and recovery: `oos_insert*`, `oos_rv_*`, `recovery.c` RVOOS table | concurrency-recovery; systems-storage | Link stamp equals chunk stamp (Q1). No header is rewritten. Stamps are unique across reuse when logging is on. | Level 3 and level 4 (intact-chain tests) | Pass | Optional realloc-and-refill probe |
| Reclaimer: `oos_delete_chain`, `oos_collect_chain_prefix`, page reclaim | concurrency-recovery | Deletes run tail first, head last, and are redo-only. No chunk is reinserted. Latch order is acyclic. | Level 3 | Pass. The comment at 1588–1592 is stale (M2). | Optional M2 |
| TC PRs `tc/pr-8954` (both repositories) | coordinator | Rulebook format; the bug path is testable by TC | Checker exit 0 for both; 0 changed files | Pass | None |

## Shared challenge question

**Q1: Can a live, intact chain written by any supported path fail the new continuation checks, either as a false-positive `ER_HEAP_OOS_CORRUPTED_RECORD` or as a debug assert?**

| Reviewer | Model | Independent answer |
|---|---|---|
| systems-storage | Opus (xhigh) | **No.** The link stamp and the chunk stamp come from one variable (`oos_file.cpp:2505-2527, 2577`). Only `oos_insert_across_pages` writes multi-chunk chains, and no header is rewritten. With no-logging, stamps repeat but stay consistent. |
| concurrency-recovery | Sonnet (xhigh) | **No.** Same safety fact, also checked for chunks that share a page with their predecessor, for redo restoring the logged image, and for a NULL stamp being an ordinary value. |

The coordinator ran the execution check: `IntactMultiChunkChainReadsBackThroughEveryLink` passes, and so do the existing multi-chunk read tests. The two answers agree on the root fact and were reached independently.

## Not-applicable domains

- HA protocol and log compatibility do not apply: there are no format changes, and the applier does not share the read path (callers-ha-tests SF-B1, SF-B2).
- No separate performance seat was assigned. The cost question went to the systems-storage seat (N6, model only).
