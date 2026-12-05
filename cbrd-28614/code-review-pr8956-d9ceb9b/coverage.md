# Coverage: CUBRID/cubrid#8956 @ d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5 (attempt 3)

The head is a pure rebase of attempt 2's `00c42a5eca` onto develop `7c02f03bcb`. `range-diff` shows both commits unchanged, and the PR patch is byte-identical (sha256 `cc9695ef…`). The review covers the new base's interaction with the PR, and replays attempt 2's runtime checks on the rebased build.

| Path / invariant | Primary (model) | Secondary | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| PR patch identity vs attempt 2 | Coordinator | – | `range-diff` `=`/`=`; patch sha256 identical (4) | Unchanged | – |
| Four develop commits under the PR (a76b0c0f68, eb4b7a676a, 8af5558c64, 7c02f03bcb). Checked: paths into locator, heap and OOS; MVCC decision; `attr_info` class choice; catalog/statistics writes; disk-compat revert vs OOS/replication; `lock_manager` | C (sonnet) | Coordinator (file overlap, `query_executor.c` and storage hunks) | No overlap with the 7 PR files; source traced (3) | No interaction | – |
| Attempt-2 safety facts: the assert is exact and live; copy on move; reuse in place | Coordinator | – | gdb: 2 copy hits per new test, recorded = source ≠ dest; mutation aborts at `locator_sr.c:7953` (4) | Clean | – |
| Unit tests | Coordinator | – | update-reuse ctest: 1 verbose + 10 repeats; full buildable OOS suite 75/75 (4) | PR tests pass in all runs | Pre-existing flake below |
| Pre-existing `OosUpdateReuse.TransactionRollbackKeepsTheChains` (from #7990, unchanged, non-partitioned table) | Coordinator | – | Failed 1 of 12 runs: header-only diff (`OR_MVCC_FLAG_VALID_INSID` and insert MVCCID 0x38 cleared by vacuum); payload, stubs and other assertions identical (4); the PR leaves the non-partitioned path unchanged (3) | Pre-existing test race, not attributed to the PR | M4 for the PR's new test, which copies the pattern |
| SQL behavior and integrity | Coordinator | – | `probe_all.sql` and `probe_txn.sql` on a debug server; `checkdb` CS and SA; server log (5) | Clean | – |
| HA replica marker into a partition row (R-HA-1, carried) | – | C | Unchanged, class-agnostic, untouched by develop (3) | Unverified, non-material | M2 (d) |
| TC PRs cubrid-testcases#4734 (67fc1561a8), private-ex#5463 (793b9ca271): 0 files each | Coordinator | – | `cubrid-tc-rules-check` PASS on both | Clean | – |
| Recovery: crash/restart | – | – | No new log record or rcvindex | Not executed | Optional |
