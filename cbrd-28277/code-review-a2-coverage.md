# Coverage: PR #8843 review, attempt 2 (head 9a70ba9222)

Snapshot: base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`, head `9a70ba9222478807762e70afd1274c5cce836ec4`, merge base = base. Prior reviewed head `cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2` (attempt 1, [code-review.md](code-review.md)).

## Changed paths

| Path | Changed since attempt 1? | Reviewer(s) | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `src/storage/oos_file.cpp` (`oos_is_slot_empty`, `oos_fix_expected_chunk`) | yes | R1 (opus) primary, R2 (sonnet) shared Q1, Q2 | Q1: only a corrupted page makes `spage_get_record(PEEK)` fail on a slot that `oos_is_slot_empty` reports occupied, and every caller of the new `ER_HEAP_OOS_CORRUPTED_RECORD` handles it by report-and-skip. Q2: the new assert holds in every reachable state of an ANCHORED OOS page. | Level 3 from both reviewers independently; level 4 for the reachable states that the debug ctest run exercises (73/73, assertions enabled); coordinator greps (`coordinator/coord-greps.txt`) | complete, no defect; M-1, M-2, M-3 | none required |
| `unit_tests/oos/test_oos_eager_diagnostics.cpp` (new test `EmptyContinuationAndOutOfRangeSlotProbesLeaveTheErrorLogClean`) | yes | R1, R2 | The test builds the stated state (head linked to an emptied continuation slot; out-of-range slotid) and checks the error log window correctly, with no leaked failure-injection state | Read by both reviewers; executed: 12/12 tests in the binary passed (`coordinator/ctest-eager-verbose.txt`) | complete, sound; does not exercise the new corrupted-slot branch (M-1) | optional test (M-1) |
| `src/loaddb/load_object.c` | no (byte-identical to attempt 1) | attempt 1 R1 | VOT offset flag bits clear | attempt 1 F8 | complete (attempt 1) | none |
| `src/storage/heap_file.c` | no | attempt 1 R1 | same | attempt 1 F8 | complete (attempt 1) | none |
| `src/thread/thread_entry.hpp` | no | attempt 1 R1, R2 | unused member removal | attempt 1 F9; build passed again at this head | complete | none |
| `src/transaction/locator_sr.c` | no | attempt 1 R2, R3 | `repl_old_key` ownership on every exit | attempt 1 F7 | complete (attempt 1) | none |
| `src/transaction/replication.c` | no | attempt 1 R2 | empty OOS-LSA queue branch | attempt 1 F5, F6 | complete (attempt 1) | release-build test still absent (M-4) |

## Shared challenge questions

| Question | Seat A | Seat B | Independent result |
|---|---|---|---|
| Q1 (corrupted-slot mapping: reachability and caller consequences) | R1, opus | R2, sonnet | Both: only corruption reaches the branch. Only `oos_delete_chain` (collect and delete passes) calls `oos_fix_expected_chunk`, and both reclaim callers of `oos_delete` route the error to `oos_reclaim_skip_if_permanent`. No caller treats the code specially. Agreed. |
| Q2 (assert validity) | R1, opus | R2, sonnet | Both: true at every latch boundary. Offset 0 on a live slot is transient inside one latched spage call (`spage_add_new_slot`), and the shift and reduce helpers apply only to UNANCHORED pages. Agreed. R1 noted that `spage_collect_statistics` (`slotted_page.c:1019-1021`) already asserts the same invariant for every OOS page in debug builds. |

## Not-applicable roles

- HA and concurrency: the delta changes no replication, locking, or latch code. The probe uses the same page fix and latch as attempt 1.

## Coverage limits

- The new `ER_HEAP_OOS_CORRUPTED_RECORD` branch was not executed. Reaching it needs a forged slot offset (M-1).
- The `replication.c` and `locator_sr.c` error paths still rest on attempt 1's source reading. There was no HA fault injection and no release build.
