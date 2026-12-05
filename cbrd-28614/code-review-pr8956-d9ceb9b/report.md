# Code review: CUBRID/cubrid#8956 (CBRD-28614): partition UPDATE reuses OOS chains (attempt 3)

- **Request:** the `cubrid-pr-flow` self-review gate, attempt 3. It reviews the pinned head `d9ceb9b22c`, first against the attempt-2 head `00c42a5eca` ([attempt-2 report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28614/code-review-pr8956-00c42a5/report.md)), and reviews the linked TC PRs.
- **Result:** no P0–P3 defect is confirmed.
  - The new head is a pure rebase onto develop `7c02f03bcb`. Both PR commits are unchanged, and the PR patch is byte-identical to attempt 2's.
  - None of the four develop commits now under the PR touches or semantically interacts with the PR's code. Reviewer C and the coordinator agree.
  - On the rebased build, every attempt-2 runtime check reproduces.
  - One test that predates the PR, `OosUpdateReuse.TransactionRollbackKeepsTheChains`, failed once in 12 runs. The cause is a vacuum timing race in the test's byte-for-byte record compare, unrelated to the PR. It is recorded as a pre-existing defect. The PR's new rollback test copies the same compare, which adds one non-blocking suggestion (M4).

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings attributed to the PR | P0 0 / P1 0 / P2 0 / P3 0 |
| Blocking | 0 |
| Non-blocking suggestions | 4: M1–M3 carried unchanged from attempt 2, plus M4 |
| Pre-existing defects | 1 (test flake, below) |
| Follow-up review required | **no** |

**Why no follow-up is required:**
- The PR patch is identical to the one attempt 2 cleared.
- The new base adds no interaction with the PR, as established by source tracing (level 3) and full runtime replay (levels 4–5).
- The one test failure is attributed by evidence to a pre-existing test race, not to the PR.
- R-HA-1 is carried unchanged at level 3. It is non-material and does not block merge.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8956](https://github.com/CUBRID/cubrid/pull/8956) (head `vimkim/cubrid:CBRD-28614`, base `develop`) |
| base_sha | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| head_sha | `d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5` |
| merge_base_sha | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Previous reviewed head | `00c42a5ecab3772fd4c895dc7b6ebebe25507d27` (merge base `64f49d205457b91858c125c99513f1e372ef15ef`) |
| Comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5`. 7 files, +367/−27. sha256 `cc9695efcf6df60a64b8116312777cc6860c67f14bda2b6f8dd7cd48f3d5408a`, identical to attempt 2 including blob hashes. |
| Prior-round comparison | The head was rebased, so `00c42a5eca` is not an ancestor and a plain incremental diff would include develop. `git range-diff 64f49d2054..00c42a5eca 7c02f03bcb..d9ceb9b22c` gives `10af6e1583 = eabedede75` and `00c42a5eca = d9ceb9b22c` ([output](evidence/range-diff.txt)). |
| Develop under the PR | [4 commits](evidence/develop-commits-under-rebase.txt), 63 files, +1544/−219. [diffstat](evidence/develop-diffstat.txt). No overlap with the 7 PR files. |
| Snapshot time | 2026-12-05 (KST). Base and head were rechecked as unchanged before publication. |
| TC PRs | [cubrid-testcases#4734](https://github.com/CUBRID/cubrid-testcases/pull/4734) (head `67fc1561a8`, 0 files), [cubrid-testcases-private-ex#5463](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5463) (head `793b9ca271`, 0 files) |

## Status of the attempt-2 findings

| Attempt 2 | Status at `d9ceb9b22c` |
|---|---|
| Blocking defects | None existed, so nothing needed a fix. |
| M1, M2, M3 (non-blocking) | Unchanged, because the patch is identical. Carried as-is and not re-litigated. |

## Rebase interaction (new base vs PR)

Reviewer C (sonnet) traced each develop commit. The coordinator independently checked file overlap, the `query_executor.c` hunk, and the storage hunks.

| Develop commit | What it changes | Interaction with the PR |
|---|---|---|
| a76b0c0f68 CBRD-28289 | `disk_compatibility_level` 11.51 → 11.5 (`release_string.c`) | None. Only log-header, backup and boot-credential checks consume it. The OOS, replication and `RVREPL_OOS_REUSE` code has no version gate, and the PR adds no rcvindex or record format. |
| eb4b7a676a CBRD-28520 | Moves `last_analyzed` and `statistics_strategy` from `_db_class` into the catalog's CLS_INFO, and removes `catcls_update_class_stats` (`heap_update_logical` on `_db_class`) | None. Catalog writes call `heap_update_logical` directly and never enter `locator_attribute_info_force` or set `reuse_oos_stubs`. The new storage is catalog pages, not heap rows. |
| 8af5558c64 CBRD-28482 | Client-side CAS statement cache. Adds `lock_class_has_conflicting_holder`, which is read-only and used only by `catalog_get_class_info_nowait`. | None. `lock_subclass` (IX lock on the destination partition) and vacuum are unchanged. |
| 7c02f03bcb CBRD-28177 | ROWNUM-alias range filter (SELECT-side parser and XASL) | None. UPDATE/MERGE/ODKU/INCR `attr_info` class selection is unchanged (`query_executor.c:20144`, `:23323`, `:24630`). The only `query_executor.c` change is a comment at 33402. |

Reviewer C's report: [reviewer-c-rebase-interaction/report.md](reviewer-c-rebase-interaction/report.md). Its R3-1 (a stale `unittestdb` could refuse to boot with `ER_SYSMETA_UPGRADE_REQUIRED`) is cleared: `oos_setup_db` and every server test booted on the rebased build.

## Confirmed findings

None attributed to the PR.

## Pre-existing defect (not attributed to the PR)

**PE-1: `OosUpdateReuse.TransactionRollbackKeepsTheChains` is timing-flaky.** It failed 1 of 12 runs at `d9ceb9b22c` (11 update-reuse runs plus the full suite) ([failure](evidence/ctest-update-reuse-verbose-failure.txt)).
- **The failing check:** [`test_oos_update_reuse_server.cpp:756`](https://github.com/CUBRID/cubrid/blob/d9ceb9b22ce7d981e3aa6c80c24d29d045a84fb5/unit_tests/oos/test_oos_update_reuse_server.cpp#L756), `EXPECT_EQ (latest_record (oid), original)`.
- **The difference is the record header only.**
  - `original` begins `A9 00 00 01 | 00 00 00 00 | 00 00 00 00 00 00 00 38 | …`.
  - The restored record begins `A8 00 00 01 | 00 00 00 00 | …`.
  - The flag byte loses `OR_MVCC_FLAG_VALID_INSID` (0x01), and the 8-byte insert MVCCID 0x38 is gone.
  - The rest of the record (column data and both OOS stubs) is byte-identical. The test's other assertions passed: the rolled-back chain was dropped, the old chains survived, and the values matched.
- **Cause:** vacuum clears the insert MVCCID of a committed insert once no snapshot needs it. This test captures `original` right after committing its insert and compares bytes after the abort. If vacuum processes the insert in between, the compare fails, although the rollback is correct.
- **Attribution:**
  - The test, its table (`t_reuse_abort`, not partitioned), and its code path predate the PR (test added in #7990) and are unchanged by it.
  - For a non-partitioned class, the PR's `reuse_oos_stubs` expression at `locator_sr.c:10167` evaluates exactly as before.
  - It passed the other 11 runs here, and all 8 runs in attempt 2.
- **Suggested fix (develop, separate from this PR):** compare the stubs and values, or compare the record after masking the MVCC header, instead of the whole record.

## Non-blocking suggestions (minor, not defects)

| ID | Status | Suggestion |
|---|---|---|
| M1 | Carried | `RollbackOfAMoveAfterReuseKeepsTheSourceChains` should assert that the first update reused the stubs (stub equality) before `update_partition_key`. |
| M2 | Carried | Tests are still missing for partitioned ODKU with OOS columns and for a replica applying a reuse marker into a partition row. |
| M3 | Carried, cosmetic | The vacuum test's filler heap is created with p0's `class_oid` and destroyed with p1's. The only effect is evicting an HFID cache entry. |
| M4 | New evidence | `RollbackOfAMoveAfterReuseKeepsTheSourceChains` ends with the same whole-record compare (`EXPECT_EQ (latest_record (restored), original)`) that makes PE-1 flaky. Its row comes from the setup script, so vacuum has usually cleared the insert MVCCID before the test captures it, and the risk is lower. It never failed in 20 runs across attempts 2 and 3. Compare stubs and values, or mask the MVCC header, as for PE-1. In attempt 2 this was reviewer A's U1, set aside "unless it ever flakes". The sibling test has now flaked. |

## Verification run by the coordinator at `d9ceb9b22c`

Build: `debug_gcc`, `ninja -k 0` under `cubrid-worktree-env-exec`, installed to the worktree's install prefix.

| Check | Result |
|---|---|
| Build | Everything builds except `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` arity), the same pre-existing failure as attempts 1 and 2. The PR and develop leave both files unchanged ([log](evidence/build-failures-preexisting.txt)). |
| Update-reuse ctests (`ctest -R update_reuse`, 1 verbose + 10 repeats) | Every PR-added test passes in all 11 runs. PE-1 failed in run 1 only. Write runs 13 cases, reclaim 7, rollback 5. Reclaim takes ≤ 6.3 s and rollback ≤ 9.3 s, against a 60 s timeout. ([cases](evidence/ctest-update-reuse-cases.txt), [repeats](evidence/ctest-update-reuse-repeat.txt)) |
| Full buildable OOS suite (`ctest -E 'test_oos_vacuum_server\|test_oos_real_vacuum'`) | 75/75 pass (274 s) ([summary](evidence/ctest-75-summary.txt)) |
| gdb copy path | Both new tests reach the move with `reuses_stubs=1` and recorded = source ≠ destination, with 2 copy hits each (len 6008). The same-partition test has 0 copies. ([log](evidence/gdb-copy-hit.txt)) |
| gdb assert mutation | Forcing the recorded class to the destination aborts at `locator_sr.c:7953` ([log](evidence/gdb-mutation.txt)) |
| SQL probes on a debug server | Values match the originals for: reuse → move with rollback and commit, savepoint rollback, committed reuse → move with rollback and commit, multi-row mixed move, ODKU stay/move, ODKU after ADD COLUMN FIRST, direct partition UPDATE, MERGE stay/move ([probe_all](evidence/probe_all.out), [probe_txn](evidence/probe_txn.out)) |
| Integrity | `checkdb -C` and `-S` both exit 0. The server error log has 0 lines matching `oos\|assert`. ([log](evidence/integrity.txt)) |
| PR CI (informational) | `gha-ci` debug and release builds pass. The test suites were still pending at review time. `Check TC PRs` fails because the empty Draft TC PRs are kept open by policy; this is a merge gate, not a code finding. |

## TC PRs

| TC PR | Files | `cubrid-tc-rules-check --pr 8956 --base origin/develop --fetch` |
|---|---|---|
| cubrid-testcases#4734 (`67fc1561a8`) | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked` ([output](evidence/tc-rules-check.txt)) |
| cubrid-testcases-private-ex#5463 (`793b9ca271`) | 0 | `PASS: 0 error(s), 1 warning(s)`. The warning is `rulebook-missing` on the base, because this repo's rulebook is `shell/`. ([output](evidence/tc-rules-check-private-ex.txt)) |

There are no TC files, so the label, Coverage, bug-path, placement, and file-split checks have nothing to judge, and there is no rulebook breach. Both rulebooks (`sql/AGENTS.md:51`, `shell/AGENTS.md:60`) say to close an empty Draft TC PR. The personal policy keeps both open until `/cubrid-pr-merge`.

## Unverified risks and dropped candidates

- **R-HA-1 (carried, level 3, non-material):** a replica applying `RVREPL_OOS_REUSE` into a partition row. The apply path is unchanged by the PR and by develop.
- **Reviewer C R3-1:** cleared (see above). **R3-3:** the pre-existing vacuum-test build break, informational.
- **Crash/restart:** not run. No new log record or rcvindex.

Candidates: Reviewer C reported 0 findings and 3 risks, of which 1 is cleared, 1 carried, and 1 informational. The coordinator found PE-1 (pre-existing) and M4.

## Coverage

See [coverage.md](coverage.md).

## Budget

- **Mode:** bounded, with no explicit user limit. No hard cap was enforced.
- **Agents:** 1 (reviewer C: sonnet, 41 tool calls against a 20–30 target, ≈134k subagent tokens). No retries.
- **Scaling:** the patch is identical to attempt 2's, so one seat covered the rebase interaction.
- **Coordinator:** rebuild, 11 ctest runs plus the full suite, gdb, SQL probes, TC checks, publication. Coordinator usage is unknown.

## Evidence

[evidence/](evidence/) holds the rebase comparison, ctest summaries and repeats, the PE-1 failure output, gdb logs, SQL probes and outputs, integrity checks, and the TC checker outputs.
