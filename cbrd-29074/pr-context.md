# PR Draft Context: CBRD-29074

- **Ticket**: `CBRD-29074` (`https://jira.cubrid.org/browse/CBRD-29074`, Sub-task under `CBRD-26978`, relates `CBRD-27873`)
- **Operation**: `create` (Draft PR)
- **Target repository**: `CUBRID/cubrid`
- **Base branch**: `develop` (source parent `5c72a93aee` is on `origin/develop`)
- **Source repository / branch**: `vimkim/cubrid` (`vk`) / `CBRD-29074`
- **SOURCE_COMMIT**: `a92596334464a47f647410d5e7588cf2340fac62`
- **Observed remote head before push**: branch `CBRD-29074` absent on `vk`
- **Proposed title**: `[CBRD-29074] Fix integer overflow in OOS stub offset bounds checks`
- **Docs branch / integration branch**: `docs/CBRD-29074-pr` -> `main`
- **Repo-relative paths**:
  - `cbrd-29074/README.md`
  - `cbrd-29074/pr-body.md`
  - `cbrd-29074/pr-context.md`
- **User standing authorization**: `"구현 시작. 포함하자."` (2026-12-17, KST), in reply to the Stage 1 report that ended with "Stage 2 승인 대기". This approves `confirmed-issue-flow` Stage 2, which includes the Draft PR, the forward-only JIRA transition, and the `cubrid-pr-flow` handoff. "포함하자" adds the `heap_oos_compute_layout()` sibling fix to the scope.
- **Scope change from plan.md**: The approved plan covered `heap_recdes_get_oos_inline_stub()` only. The user asked to include the `heap_oos_compute_layout()` sibling. While implementing it, a third instance in the same expansion path was found: `heap_oos_parse_stubs()` / `heap_oos_read_stub()` read the stub at `header_size + offset` before any bounds check (a negative offset reads about 2GB before the record). It is fixed in the same commit by locating the stub through `heap_recdes_get_oos_inline_stub()` first.
- **TC repositories**: no changes (the verification matrix assigns every item to `unit_tests`).
- **Proposed operations**:
  1. Land docs (`cbrd-29074/README.md`, `cbrd-29074/pr-body.md`, `cbrd-29074/pr-context.md`) to `my-cubrid-docs` `main` with `git-tier1-land`.
  2. Set `branch.CBRD-29074.pushRemote = vk` and push `CBRD-29074` (`a92596334464a47f647410d5e7588cf2340fac62`) to `vk` (`vimkim/cubrid`).
  3. Create a Draft PR on `CUBRID/cubrid` targeting `develop` with `--assignee vimkim`.
  4. Forward-only JIRA transition `Confirmed -> Analysis` (`cubrid-jira transition CBRD-29074 --to "Start Analysis" --yes`).
  5. Hand off with `cubrid-pr-flow start --pr <N> --ticket CBRD-29074 --json`.

## Local verification (debug_gcc_unit, GCC 11.5)

- Before the fix (installed library built from `5c72a93aee`, new tests): `CorruptedFourByteOffsetsNearIntMaxDoNotLocateAStubOutsideTheRecord` failed ("end offset near INT_MAX": `NO_ERROR` instead of `ER_FAILED`); `test_oos_boundaries` ended with SegFault in `ExpandRejectsCorruptedFourByteOffsetsInsideTheRecord`.
- Only the old `heap_oos_compute_layout()` check restored: the death test failed with "died but not with expected error" (the child crashed in the ~2GB copy).
- After the fix: `ctest -R '^test_oos_boundaries$'` 3/3 passed; gtest 10/10 OK.
- Full configured `ctest` (100 tests, host load average ~117 on 80 cores): 97 passed.
  - `test_oos_trigger_threshold`, `test_oos_concurrent_insert_3`: Timeout (60 s) with no output; both passed on an immediate rerun (39 s, 59 s).
  - `test_oos_vacuum_server` `HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`: expects `ER_HEAP_OOS_BAD_INLINE_HEADER`, gets `ER_FAILED`, then SIGTRAP. Pre-existing: `c1d6e687bf` (CBRD-26929, #8884, merged 2026-12-16) changed `heap_recdes_get_oos_slots()` from `heap_oos_parse_inline_ref()` (sets ER_HEAP_OOS_BAD_INLINE_HEADER) to `heap_oos_parse_inline_stub()` (bare ER_FAILED). For this input (16-byte field) both the old and the new stub check return ER_FAILED, so this PR does not change the result. Candidate follow-up issue against CBRD-26929.
- Stage 1 standalone repro against `libcubrid.so`: 3 out-of-record stubs before the fix, 0 after.
- Code style: `.github/workflows/codestyle.sh` (GNU indent 2.2.11, astyle 3.1) produces no diff on the three changed files; lefthook codestyle passed.
- Note: the OOS ctest fixtures load the installed library through `LD_LIBRARY_PATH` before the build tree RUNPATH, so install before each ctest run.

## cubrid-static-check (`5c72a93aee`..`a925963344`)

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged |

Complexity deltas: `heap_oos_compute_layout` length +4, `heap_oos_parse_stubs` CCN +1 / length +8, `heap_recdes_get_oos_inline_stub` length +2. No finding needs action.

## Published Result (2026-12-17 KST)

- **Docs**: landed on `my-cubrid-docs` `main` as `25362176` (`git-tier1-land`).
- **Source push**: `vk/CBRD-29074` = `a92596334464a47f647410d5e7588cf2340fac62` (branch was absent before; `branch.CBRD-29074.pushRemote = vk`).
- **PR**: `CUBRID/cubrid#9311` (`https://github.com/CUBRID/cubrid/pull/9311`), `isDraft: true`, base `develop`, assignee `vimkim`.
- **Body verification**: `body_matches: true`, sha256 `d4d5129af788b98126b3e8b26720dab88318741d087ee44e715ee5eff0b4b250`.
- **JIRA**: `Confirmed -> Analysis` via `Start Analysis` (verified `Analysis`).
- **cubrid-pr-flow start**: self-review `running` (attempt 1), Greptile `requested`, CI `pending`. `/run all` held by the TC base check: `tc-ahead-of-engine` on both TC repositories (engine base `5c72a93aee` is 8 commits behind `develop`). The engine branch must be synced to the latest `develop` before CI; waiting for the user's choice (rebase with force-push needs explicit approval).

## Follow-up round (2026-12-17 KST)

- **Rebase**: engine branch rebased onto `develop` `a121b471cc` and force-pushed with the user's approval (one push): head `1107f595d3def3dcfe6e9194fab514ef2747458d`. Self-review verdict (pinned `a925963344`, identical patch) carried to the new head.
- **CI request 280** (run [50005029645](https://github.com/CUBRID/cubrid/actions/runs/50005029645), head `1107f595d3`): failure. build debug/release, test_medium, test_sql passed. test_shell failed on two known strict-flaky testcases not related to this change: `shell/_37_elderberry/cbrd_23990_qcache_overflow` (0.7% failure rate, 14 days) and `shell/_06_issues/_26_2h/cbrd_27923` (97.6% failure rate across 107 PRs, CBRD-27923). Optional test_sql_by_cci also failed, as on #9259, #9275 and #9279 in the same hour.
- **P3 review notes T1-T4 fixed** (user decision) in `0e785523b71adc9907b6246d9125a8c1950d3fba`:
  - T1: case label renamed to "start offset whose end wraps".
  - T2: stub addresses compared as `const void *`.
  - T3: new expand case with a first offset inside the offset table before a valid stub at location 1; `assert_release` there now has the message "first VOT offset inside the offset table". The other T3 gaps (Internal LOB stub through `parse_stubs`, 1/2-byte tables, MVCC header) were not added.
  - T4: `heap_oos_parse_stubs()` locates each stub once and decodes it through the new `heap_oos_decode_located_stub()`, shared with `heap_oos_parse_inline_stub()`; `heap_oos_read_stub()` reads the located 24-byte field and drops its own length guard. The locator-failure error still names a NULL OID, because no stub can be read; this is now stated in a comment. `<initializer_list>` included; `(void) setrlimit`.
- **Verification at `0e785523b7`**: `test_oos_boundaries` 10/10. With the first-offset check disabled, the new case fails (verified, then restored). Full OOS ctest 99/100; the one failure is `test_oos_vacuum_server` (below). `cubrid-static-check 1107f595d3..0e785523b7` with the build compile database: 0 new cppcheck, clang-tidy and CPD findings, no complexity flag. lefthook codestyle passed.
- **`test_oos_vacuum_server` on develop**: reproduced with the engine sources at `a121b471cc` (`HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute`: -1 instead of -1396). The SIGTRAP is gtest break-on-failure, not an engine assert. Already tracked as [CBRD-29089](https://jira.cubrid.org/browse/CBRD-29089) (Open); no new issue.
- **cubrid-pr-flow start** for `0e785523b7`: self-review attempt 3 in `w34E:t3`, Greptile requested, CI request 289 ([receipt](https://github.com/CUBRID/cubrid/pull/9311#issuecomment-7804832654)).
- **Self-review attempt 3** at `0e785523b7`: no confirmed defects, two optional notes (N1: the T3 coverage cases the user chose not to add; N2: no action). No Greptile threads. Closed with `cubrid-pr-flow minor-resolved`, with no code change; it posted no second `/run all`.
- **CI request 289** (run [50045009377](https://github.com/CUBRID/cubrid/actions/runs/50045009377), head `0e785523b7`): failure. build debug/release, test_medium, test_sql passed. test_shell failed on one testcase, `shell/_06_issues/_26_2h/cbrd_27923` (strict flaky, 97.9% failure rate across 117 PRs in 14 days, CBRD-27923). Optional test_sql_by_cci failed on shards 03, 06 and 08, as in run 50005029645. No TC Merge Gate check appears on the PR.
