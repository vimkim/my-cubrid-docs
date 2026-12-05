# Code review round 3: CUBRID/cubrid#8955 (CBRD-27982) at `7b96e2dfe8`

Review goal: re-review PR #8955 at its new head. First, verify the change since the [round-2 review](pr-8955-code-review-round2.md) of `ce9d7e6c3b`. Then check that it adds no defect.

**Result: no confirmed defect.** Round 3 is a pure rebase onto `develop` `7c02f03bcb`.

- `git range-diff` marks both PR commits as identical (`=`).
- The PR's own patch against its merge base has the same SHA-256 as in round 2.
- None of the four upstream commits brought in by the rebase touches a file or symbol that the change depends on.
- A coordinator replay on the new base gives the same results as round 2: the regression test passes 3/3, and it fails when only the `file_manager.c` hunk is reverted.

Round 2 had no blocking findings, so there is nothing to verify as fixed. Its non-blocking notes still apply.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. The PR's code is unchanged and the new base was checked by replay. |
| Findings | P0 0, P1 0, P2 0, P3 0 (non-blocking notes carried over from round 2) |
| Repository / PR | [CUBRID/cubrid#8955](https://github.com/CUBRID/cubrid/pull/8955), draft, base `develop` |
| Base (`develop`) | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Head | `7b96e2dfe85c57514dadd4fb0b96dacae5290881` |
| Merge base | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` (the PR is rebased onto the current `develop` tip) |
| Previous reviewed head | `ce9d7e6c3b8fa81c0133ada9e6d147650510d055` ([round-2 report](pr-8955-code-review-round2.md)) |
| PR comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a 7b96e2dfe85c57514dadd4fb0b96dacae5290881` (3 files, +179 −7; patch SHA-256 `60b04a720c6e4452ded7976e43a052dd3e4420820c2462fe1921e9797a1c09a7`, the same as round 2) |
| Raw incremental diff | `git diff ce9d7e6c3b8fa81c0133ada9e6d147650510d055 7b96e2dfe85c57514dadd4fb0b96dacae5290881`: 63 files, all from upstream `develop` commits (SHA-256 `49baedf87f1c2a3a0a027c1b2a90370ac0294340bced4c484035c72792817c69`) |
| Snapshot | 2026-12-05. The head and base were rechecked and unchanged before publication. |
| Linked TC PRs | [cubrid-testcases#4733](https://github.com/CUBRID/cubrid-testcases/pull/4733) and cubrid-testcases-private-ex#5462: 0 changed files |

## The delta

[`range-diff.txt`](pr-8955-review-a3-evidence/range-diff.txt):

```
1:  410e32dfd9 = 1:  6ed19f5537 [CBRD-27982] Reuse a dropped heap file only when no active transaction got its MVCCID before the drop
2:  ce9d7e6c3b = 2:  7b96e2dfe8 [CBRD-27982] Make the reused-heap regression test examine the dropped file whatever the candidates
```

The rebase brings in four upstream commits between the old merge base `64f49d2054` and the new base `7c02f03bcb`:

- `a76b0c0f68` CBRD-28289: disk compatibility level
- `eb4b7a676a` CBRD-28520: class statistics catalog
- `8af5558c64` CBRD-28482: CAS statement cache
- `7c02f03bcb` CBRD-28177: ROWNUM-alias range filter

**Interaction check:** none of them changes the following:

- the files `heap_file.c`, `file_manager.c`, `vacuum.c`, `mvcc_table.cpp`, `log_tran_table.c`, or anything under `unit_tests/oos/`;
- any of these symbols: `heap_create`, `xheap_create`, `heap_reuse`, `file_tracker`, `vacuum_is_file_dropped`, the dropped-file list, `oldest_visible`, `heap_alloc_new_pages`, `xheap_destroy`, `file_create_heap`, `DONT_REUSE`.

The only matching line is an unrelated removed `heap_create_update_context` call in `catalog_class.c`. The search was `git diff 64f49d2054 7c02f03bcb` with a symbol grep. The replay below shows the result in practice.

## Prior findings: status at `7b96e2dfe8`

| Item | Status |
|---|---|
| Round 2 blocking findings | None existed |
| R1: a failing `ASSERT` in `update_row_to_new_oos ()` bypasses the guard's `log_abort` (failure path only) | Unchanged; still non-blocking |
| R2: a misleading second failure at test line 998 in the regression case | Unchanged; still non-blocking |
| N3: the test file needs open PR #8895 to compile | Unchanged. #8895 is still OPEN, and the replay again needed its test-only commit `59128a630c`. |
| E1 (pre-existing): `file_create ()` VFID reuse checks only the creator's MVCCID | Unchanged and outside the PR's scope. A separate JIRA issue is still recommended. |

## Confirmed findings

None.

## Verification

The coordinator replayed both runs in a throwaway worktree: head `7b96e2dfe8`, plus the test-only commit `59128a630c` from #8895, built as debug_gcc with a scratch install and a scratch `CUBRID_DATABASES`.

| Check | Source change | Result | Artifact |
|---|---|---|---|
| `ctest -R '^test_oos_real_vacuum_reused_heap$' --repeat until-fail:3` | none | **Passed 3/3** (2.1-3.6 s) | [ctest-head.txt](pr-8955-review-a3-evidence/ctest-head.txt) |
| Same test with `src/storage/file_manager.c` reverted to the new base | fix hunk reverted | **Failed** at test line 977: `vacuum skipped the chain that T's UPDATE dropped in heap file 0\|5440, which reuses the dropped file`. The SIGTRAP is gtest `break_on_failure`, as in earlier rounds. | [ctest-base-hunk-reverted.txt](pr-8955-review-a3-evidence/ctest-base-hunk-reverted.txt) |
| `cubrid-tc-rules-check --repo <cubrid-testcases> --pr 8955 --base origin/develop --fetch` | `origin/tc/pr-8955` `72c1145de5` vs `origin/develop` | exit 0, `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped` | [tc-rules-check.txt](pr-8955-review-a3-evidence/tc-rules-check.txt) |
| Same checker on a cubrid-testcases-private-ex checkout | `origin/tc/pr-8955` `c42c4ad2d5` vs `origin/develop` | exit 0, `PASS` with 1 checker warning: the shell repository has no `sql/rules/writing-rules.md`. This is about which rulebook the checker reads, not a TC breach. | [tc-rules-check-private-ex.txt](pr-8955-review-a3-evidence/tc-rules-check-private-ex.txt) |
| GitHub checks on the head (snapshot) | head `7b96e2dfe8` | `code-style`, `pr-style`, `license`, and `memory-monitor-check` passed. `cppcheck`, Greptile, and gha-ci run [47489355889](https://github.com/CUBRID/cubrid/actions/runs/47489355889) (builds plus the medium, shell, sql, and sql_by_cci suites) were pending. `Check TC PRs` failed because the draft TC PRs are open, which is expected until the final merge handoff. | `gh pr checks` |

The 20-candidate ordering probe from round 2 was not rerun. The test code is byte-identical, and the rebase changed no tracker, heap-reuse, or vacuum code.

## Linked TC PR review

| Repository | TC PR | Head | Changed files | Rulebook result |
|---|---|---|---|---|
| CUBRID/cubrid-testcases | #4733 (draft, base `develop`) | `72c1145de5` (init commit `077622574b` plus a bot merge "Merge develop into tc/pr-8955") | 0 | Reread `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, and `sql/rules/writing-rules.md` at `origin/develop`. The checker passes with 0 files, so there is no label, Coverage line, placement, or known wrong result to judge. |
| CUBRID/cubrid-testcases-private-ex | #5462 (draft, base `develop`) | `c42c4ad2d5` (init commit `b7424c85ff` plus a bot merge from develop) | 0 | Reread `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, and `shell/rules/writing-rules.md`. No shell TC changed. |

The new TC PR commits are the bot's merges of `develop` into `tc/pr-8955`. The rulebook allows this: such a merge "adds no change of another branch to its TC PR, which goes to develop". The engine-level GoogleTest is still the right vehicle (see round 1).

The rulebooks say to close an unchanged draft TC PR (`sql/AGENTS.md` line 51, `shell/AGENTS.md` line 60). The owner's personal policy keeps both TC PRs open until `/cubrid-pr-merge`, and it takes precedence. Rulebook breaches: none.

## Coverage

| Scope | Owner | Evidence | Result |
|---|---|---|---|
| PR patch identity across the rebase | Coordinator | `git range-diff`, patch SHA-256 | Identical to round 2 |
| Upstream commits brought in by the rebase, checked against the change's files and symbols | Coordinator | Diff and symbol search, level 2 | No interaction |
| Production fix and regression test behavior on the new base | Coordinator | Replay in both directions, level 4 | Unchanged |
| Production fix safety (oldest-visible bound), test design | Rounds 1-2 | Unchanged code | No defect |
| TC PRs | Coordinator | Checker, level 4; rulebooks read | No changes, no breach |

Reviewer agents: none this round. The PR's code is byte-identical to round 2, which was reviewed with one reviewer, and to the round-1 production code, which two reviewers checked independently. The coordinator covered the only new input, the upstream base, by interaction search and replay.

## Budget

- **Mode:** bounded, with no user-supplied absolute budget and no hard cap enforced.
- **Agents:** none.
- **Coordinator:** one debug build, one incremental rebuild, two ctest runs, and two checker runs.

## Publication notes

- The author is the authenticated account (`vimkim`), so no formal GitHub approval was submitted.
- The round-1 and round-2 reports stay unchanged as the record of their heads.
