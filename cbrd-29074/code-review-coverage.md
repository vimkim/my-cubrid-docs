# Coverage: code review of CUBRID/cubrid#9311 (CBRD-29074)

Snapshot: base `7a6644047007a95435ab391dd8bece98b1b256b4`, head `a92596334464a47f647410d5e7588cf2340fac62`, merge base `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`. Report: [code-review.md](code-review.md).

## Changed paths

| Path / hunk | Primary reviewer (model) | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/heap_file.c` `heap_recdes_get_oos_inline_stub()` | Systems + Storage (opus); challenged by Callers + Tests (sonnet) | No signed overflow; an accepted stub lies inside the record; same accept set as before for non-overflow inputs | Path argument (level 3), UBSan/`-ftrapv` models, extracted-function harness on base and head (level 4), real unit test on head and base (level 4) | Pass | none |
| `src/storage/heap_oos.cpp` `heap_oos_parse_stubs()` | Systems + Storage | Every OOS stub, Internal LOB included, is located inside the record before it is read; no legitimate record is rejected; error contract unchanged | Writer layout and insert/update validation (level 3); `INT_MIN` unit case passes on head and segfaults on base (level 4) | Pass | P3 T4 (duplicated location, null OID in the message) |
| `src/storage/heap_oos.cpp` `heap_oos_compute_layout()` | Systems + Storage | Every subtraction works on non-negative values; every `src` range read by `heap_oos_write_record()` lies in `[0, src_length)` | Induction argument (level 3), layout model, `EXPECT_DEATH` case passes on head (level 4) | Pass | NDEBUG branch checked from source only |
| `unit_tests/oos/test_oos_boundaries.cpp` | Callers + Tests (sonnet) | Labels match the arithmetic; tests fail on base and pass on head; death-test mechanics; registration | Hand arithmetic, real ctest runs on head (10/10) and base (failure plus SegFault) | Pass | P3 T1, T2, T3 |

## Callers and cross-domain boundaries

| Boundary | Owner | Result |
|---|---|---|
| Other locator callers: heap_file.c:13253, 14030, 15468, 15814, 38445; locator_sr.c:18589, 18725, 18786, 18840; heap_oos.cpp:392, 1216; heap_oos_value_ref.cpp:53 | Callers + Tests | Accept set unchanged for legitimate records; no stale `*stub_out` |
| Consumers of `heap_oos_expand_record_with()` / `heap_record_replace_oos_oids()`: the heap get paths and CDC `cdc_expand_oos_record()` (log_manager.c:14545) | Callers + Tests | Error code and return contract unchanged |
| Vacuum and dropped-reference collection: `heap_recdes_get_oos_slots()`, `heap_chkoos_record()` | Callers + Tests | Behavior changes only for overflow inputs |

## Shared challenge question

"Is there any VOT entry value or record length for which the new code (a) evaluates a signed overflow, (b) returns a stub or range outside the record, or (c) rejects a record the old code accepted that the engine legitimately produces?"

| Reviewer | Model | Independent answer |
|---|---|---|
| Systems + Storage | opus | No, for all three parts (a), (b) and (c). Path argument plus a UBSan model: 0 overflows, 0 mismatches, 0 range violations. |
| Callers + Tests | sonnet | No counterexample. Path argument plus `-ftrapv` models and an extracted-function harness covering 1-, 2- and 4-byte offset tables and all 8 MVCC header sizes. |

## Not-applicable roles

| Role | Reason |
|---|---|
| Concurrency | The change is a pure computation over a record image the caller already holds (copied, or under a latch). It touches no shared state, lock or latch. |
| Recovery | No log record, undo or redo function, or vacuum ordering changes. Recovery-time readers use the same locator, and only overflow inputs give a different result. |
| HA | No replication or log format changes. The CDC consumer only passes the error code on. |

## Testcase PRs

| PR | Changed files | Checker | Rulebook judgment |
|---|---|---|---|
| cubrid-testcases#5176 (`tc/pr-9311` @ `beb52348d4`) | 0 | PASS, 0 TC files | Not applicable: no TC changed. The defect is reachable only through corruption and is covered by a unit test. |
| cubrid-testcases-private-ex#5922 (`tc/pr-9311` @ `88d190a3cd`) | 0 | PASS, 0 TC files | Same as above. |

## Coverage gaps

- cppcheck timed out on `heap_file.c`.
- The NDEBUG branch of the death test was not executed.
- No end-to-end server run with a corrupted heap page.

None of these leaves a material safety fact unverified.
