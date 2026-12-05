# Code review: CUBRID/cubrid#8956 (CBRD-28614): partition UPDATE reuses OOS chains (attempt 2)

- **Request:** the `cubrid-pr-flow` self-review gate, attempt 2. It reviews the pinned head `00c42a5eca`, starting with the delta since the attempt-1 head `10af6e1583` ([attempt-1 report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28614/code-review-pr8956-10af6e1/report.md)), and reviews the linked TC PRs.
- **Result:** no P0–P3 defect is confirmed. Attempt 1 had no blocking defect, so nothing needed fixing. The delta is one commit that applies attempt 1's non-blocking suggestions:
  - S1: a debug assert on the partition-move path
  - S2: comment corrections for ODKU on a partitioned table
  - S3 (a) and (b): two new tests

  Both reviewers independently agree the new assert tests exactly the hazard and fires on no legitimate route. The coordinator ran it in gdb: it is live and aborts when the hazardous state is forced. No regressions found.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Blocking | 0 |
| Non-blocking suggestions | 3 (M1–M3 below) |
| Follow-up review required | **no** |

**Why no follow-up is required:**
- Every changed path in the delta has an owner and a terminal result.
- Outside the tests, the delta changes only comments and one debug assert with no side effects. Release-build behavior is identical to attempt 1, which reached `no-confirmed-findings` with runtime replays.
- Attempt 1's one residual risk, R-HA-1 (a replica applying a reuse marker into a partition row), is unchanged at level 3 and is not touched by the delta. It does not block merge.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8956](https://github.com/CUBRID/cubrid/pull/8956) (head `vimkim/cubrid:CBRD-28614`, base `develop`) |
| base_sha | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (unchanged since attempt 1) |
| head_sha | `00c42a5ecab3772fd4c895dc7b6ebebe25507d27` |
| merge_base_sha | `64f49d205457b91858c125c99513f1e372ef15ef` (unchanged) |
| Previous reviewed head | `10af6e1583bbef9b140d8c1178b62fd7cc40592b` |
| Delta | `git diff 10af6e1583bbef9b140d8c1178b62fd7cc40592b 00c42a5ecab3772fd4c895dc7b6ebebe25507d27`. 7 files, +110/−11, one commit. sha256 `7927c1b4f43d21dce4c74f6b3a08a31661ad55afea3eee7b2e9a01340f033c3b`. |
| Full PR | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 00c42a5ecab3772fd4c895dc7b6ebebe25507d27`. 7 files, +367/−27. sha256 `cc9695efcf6df60a64b8116312777cc6860c67f14bda2b6f8dd7cd48f3d5408a`. No renames, binaries, or submodules. |
| Snapshot time | 2026-12-05 (KST). Base and head were rechecked as unchanged at 13:11 +09:00, before publication. |
| TC PRs | [CUBRID/cubrid-testcases#4734](https://github.com/CUBRID/cubrid-testcases/pull/4734) (head `5a6c379552`, 0 files) and [CUBRID/cubrid-testcases-private-ex#5463](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5463) (head `3952e9b14c`, 0 files) |

## Status of the attempt-1 findings

| Attempt 1 | Status at `00c42a5eca` |
|---|---|
| Blocking defects | None existed, so nothing needed a fix. |
| S1: debug assert | **Addressed.** The assert is at [`locator_sr.c:7953`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/transaction/locator_sr.c#L7953): `assert (pending == nullptr \|\| !pending->reuses_stubs_of (real_class_oid))`. It sits on the move path, after pruning and `lock_subclass`, before `locator_move_record`. The author chose this form over "the row's class equals `attr_info`'s class". Reviewer B showed that the latter cannot be asserted: ODKU and root-routed UPDATE legitimately record the root, which differs from the row's class. The chosen condition is the exact hazard (see below). |
| S2: ODKU comment | **Addressed.** The comments at [`heap_file.c:16066`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/storage/heap_file.c#L16066), [`heap_oos.cpp:316`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/storage/heap_oos.cpp#L316), [`heap_pending_record.hpp:77`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/storage/heap_pending_record.hpp#L77), and [`locator_sr.c:10163`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/transaction/locator_sr.c#L10163) now say that ODKU on a partitioned table records the root, which owns no OOS file, so the value is always copied. This matches `query_executor.c:22270` (`assert (attr_info->class_oid == pcontext->root_oid)`). |
| S3 (a): reuse → move → vacuum | **Addressed** by `VacuumReclaimsTheSourceChainsOfARowThatReusedThemAndMoved`. |
| S3 (b): abort of a move after reuse | **Addressed** by `RollbackOfAMoveAfterReuseKeepsTheSourceChains`. |
| S3 (c): ODKU with OOS columns on a partitioned table, (d): HA replica marker into a partition row | Not added. Carried as non-blocking M2. The coordinator's SQL probes cover (c) at the SQL level (below). |

## Confirmed findings

None.

## Non-blocking suggestions (minor, not defects)

| ID | Source | Suggestion |
|---|---|---|
| M1 | Reviewer A (N1) | `RollbackOfAMoveAfterReuseKeepsTheSourceChains` does not check that the first, uncommitted update actually reused the stubs. If the reuse plan silently fell back to writing new chains, the test would still pass, testing only a plain move rollback. Add `ASSERT_EQ (oos_column_of (latest_record (oid), attr_c1).stub, old_c1.stub)` (and the same for c2) before `update_partition_key`, as the vacuum test does. The gdb run shows the move saw disk stubs with a reuse plan, but that does not tell reused stubs apart from new chains. |
| M2 | Carried from attempt-1 S3 | Regression tests are still missing for (c) ODKU on a partitioned table with OOS columns and (d) a replica applying a reuse marker into a partition row. The replica path passes `pending == nullptr` ([`locator_sr.c:9523`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/transaction/locator_sr.c#L9523)) and is untouched by the PR's new logic. |
| M3 | Reviewers A (U2) and B (N1), cosmetic | In the vacuum test, `close_log_block` creates the filler heap while `class_oid` is p0. `TearDown` then destroys it with p1's OID after `find_setup_row (p1)`. The only effect is evicting an HFID cache entry for p1 (`vacuum.c:6819`), which reloads on demand. Do the p1 checks after the filler is gone, or reopen p0 before `TearDown`. |

Observation, not a finding: ODKU on a partitioned table, or any UPDATE whose `attr_info` is the root, always copies OOS values instead of reusing them. A future optimization could record the row's real class. The comments now document this.

## Safety facts for the delta

| Fact | Owner | Evidence | Level |
|---|---|---|---|
| The assert fires on no legitimate route. The recorded class is set only at `heap_file.c:16072` (`attr_info->class_oid`), and only `locator_attribute_info_force` passes a non-null `pending`. Executor UPDATE and MERGE record the row's class. ODKU and unique-btid pruning record the root, which is never a destination. A direct partition UPDATE that would move a row fails with `ER_INVALID_DATA_FOR_PARTITION` before the assert. INCR records the row's class or the root. FK and domain upgrade never reach the move branch. Replica and copyarea flush pass `pending == nullptr`. | A, B independently | Route tables (3). 75/75 OOS ctests and SQL probes on the debug build show no abort (4–5). | 3–5 |
| The condition equals the hazard. Finalization keeps a stub iff `reuses_stubs_of (destination)` ([`heap_oos.cpp:311`](https://github.com/CUBRID/cubrid/blob/00c42a5ecab3772fd4c895dc7b6ebebe25507d27/src/storage/heap_oos.cpp#L311)). The chains are in the source row class's file, and a move has destination ≠ source. So a kept stub is wrong iff recorded == destination. On the non-move path, destination = the row's class (`heap_get_class_oid`), so keeping is correct and copying is safe. | A, B | Source (3). gdb in both new tests: `recorded = source = (0\|213\|5)`, `dest = (0\|213\|6)` (and `\|8` → `\|9`), with reuse active (4). | 4 |
| `partition_prune_update` cannot change the recorded class before the assert. It takes `const heap_pending_record *` and only reads values through it. | A, B | Source (3) | 3 |
| The assert is live in debug builds. | Coordinator | gdb mutation: at line 7953, set `pending->m_reused_stubs_class = real_class_oid` in `PartitionMoveWritesChainsInTheDestination`. It aborts with `locator_sr.c:7953: ... Assertion` and SIGABRT. | 4 |
| Release builds have no reachable hazard. | A, B | No route reaches the condition (3) | 3 |

## Verification run by the coordinator

Build: `debug_gcc` preset, incremental `ninja -k 0` under `cubrid-worktree-env-exec` at `00c42a5eca`, installed to the worktree's `~/.cub/install/.../debug_gcc`.

| Check | Command / setup | Result |
|---|---|---|
| Build | `ninja -C build_preset_debug_gcc -k 0` | Everything builds except `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` arity). These fail on develop already, are fixed by #8895, and are not touched by this PR. Same as attempt 1. |
| Update-reuse ctests | `ctest -R update_reuse` (1 + verbose + 5 repeats) | 6/6 pass in all 7 runs. Reclaim takes 5.3–6.8 s and rollback 8.3–9.3 s, against a 60 s timeout. |
| Filter placement | `ctest -R update_reuse -V` | Write runs 13 cases, reclaim 7, rollback 5. Each new test runs once, in the intended ctest. No case from attempt 1 is dropped. |
| Full buildable OOS suite | `ctest -E 'test_oos_vacuum_server\|test_oos_real_vacuum'` | 75/75 pass (332 s), with the assert compiled in. |
| Copy path in new tests | gdb breakpoints on `heap_oos_copy_reused_value` and `locator_sr.c:7953` | Both new tests hit the move with `reuses_stubs=1`, recorded = source ≠ destination, and 2 copy hits of length 6008. `PartitionKeyUpdateWithinThePartitionReusesChains` has 0 copies. |
| Assert mutation | gdb sets the recorded class to the destination | SIGABRT at `locator_sr.c:7953` |
| SQL probes (CS, debug server) | `probe_all.sql` (autocommit) and `probe_txn.sql` (`--no-auto-commit`) on a LIST/RANGE-partitioned table with two 6000-byte `BIT VARYING` columns | Values equal the originals for: reuse → move in a transaction, rollback, savepoint rollback, committed reuse → move rolled back and committed, multi-row mixed move, ODKU stay/move, ADD COLUMN FIRST + ODKU, direct partition UPDATE, MERGE stay/move. |
| Integrity | `cubrid checkdb -C`, then `-S` after stop. Server error log scanned. | Both exit 0. 0 lines matching `oos\|assert` in the server error log. |

Note: the first probe run used csql's default autocommit, so its `ROLLBACK` and savepoint lines had no effect. That was a harness error, not a defect, and the transactional cases were rerun with `--no-auto-commit` (`probe_txn.out`).

Greptile reviewed `00c42a5eca` and reported no new defects. There are no inline review threads.

## TC PRs

| TC PR | Files | `cubrid-tc-rules-check --pr 8956 --base origin/develop --fetch` |
|---|---|---|
| cubrid-testcases#4734 | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked` ([output](evidence/tc-rules-check.txt)) |
| cubrid-testcases-private-ex#5463 | 0 | `PASS: 0 error(s), 1 warning(s)`. The warning is `rulebook-missing` on the base (`sql/rules/writing-rules.md`), because this repo's rulebook is `shell/` ([output](evidence/tc-rules-check-private-ex.txt)) |

There are no TC files, so the label, Coverage line, bug path, placement, and file-split checks have nothing to judge, and there is no rulebook breach. Both rulebooks (`sql/AGENTS.md:51`, `shell/AGENTS.md:60`) say to close an empty Draft TC PR. The personal policy keeps both open until `/cubrid-pr-merge`, which closes them together with the engine merge. The engine change is covered by unit tests and the coordinator probes.

## Unverified risks and dropped candidates

- **R-HA-1 (carried, level 3, non-material):** a replica applying `RVREPL_OOS_REUSE` into a partition row. The apply path is class-agnostic, unchanged, and passes `pending == nullptr`. Decisive check: an HA pair test (M2 (d)).
- **Reviewer A U1** (byte-compare of the restored record could flake if vacuum touched the setup row's header): disproven within bounds. The rollback ctest passed 8 of 8 runs.
- **Reviewer B risks 1–4** (timing, debug execution of the assert, byte restore across a move, ODKU/MERGE/root-routed moves on a debug build): all executed above and clean.
- **Dropped:** Reviewer A N2 (keep the full-record compare; no action). Reviewer B N3 (ODKU always copies) is recorded above as an observation.
- **Crash/restart:** not run. Neither the delta nor the PR adds a log record or rcvindex.

Candidates: Reviewer A 0 findings, 2 suggestions, 2 risks. Reviewer B 0 findings, 3 suggestions, 4 risks. After deduplication, 3 non-blocking suggestions remain (M1–M3).

## Coverage

See [coverage.md](coverage.md). Shared question Q-A2 went to Reviewer A (opus) and Reviewer B (sonnet), who answered independently. Both said the assert is exact, never fires on a legitimate route, and `pending` is const through pruning.

Reviewer reports: [A: concurrency/recovery/locator](reviewer-a-concurrency-recovery/report.md), [B: systems/HA/tests](reviewer-b-systems-ha-tests/report.md).

## Budget

- **Mode:** bounded, with no explicit user limit. No hard cap was enforced; overshoot was possible.
- **Agents:** 2 (A: opus, 44 tool calls; B: sonnet, 60 tool calls, over its 25–40 target). No retries.
- **Scaling:** the delta is small, and attempt 1 already covered the full PR with 3 seats.
- **Coordinator reservation:** build, ctest, gdb, SQL probes, TC checks, adjudication, publication.
- **Measured usage:** subagent token totals are A ≈124k and B ≈195k. Coordinator usage is unknown, and per-agent account attribution is unavailable.

## Evidence

Filtered logs from the coordinator's runs are in [evidence/](evidence/):
- ctest: [update-reuse cases per ctest](evidence/ctest-update-reuse-cases.txt), [5 repeats](evidence/ctest-update-reuse-repeat.txt), [75-test suite](evidence/ctest-75-summary.txt)
- gdb: [copy and assert hits](evidence/gdb-copy-hit.txt) ([commands](evidence/gdb-cmds.txt)), [assert mutation](evidence/gdb-mutation.txt) ([commands](evidence/gdb-mutation-cmds.txt))
- SQL probes: [probe_all.sql](evidence/probe_all.sql) / [out](evidence/probe_all.out), [probe_txn.sql](evidence/probe_txn.sql) / [out](evidence/probe_txn.out), [checkdb and server log](evidence/integrity.txt)
- Build: [pre-existing build failures](evidence/build-failures-preexisting.txt)
- TC checker: [cubrid-testcases](evidence/tc-rules-check.txt), [cubrid-testcases-private-ex](evidence/tc-rules-check-private-ex.txt)
