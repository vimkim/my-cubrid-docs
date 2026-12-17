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
