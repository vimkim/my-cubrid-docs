# CBRD-28550 PR draft context

Resume metadata for [pr-body.md](pr-body.md). This file is not uploaded.

## Source and target

| Field | Value |
| --- | --- |
| Ticket | CBRD-28550 (Sub-task of CBRD-26978; found in CBRD-28537 POC) |
| SOURCE_COMMIT | `475cec71b21c883a220487aa6e1f12c5231b8695` |
| Source repository / branch | `vimkim/cubrid` / `CBRD-28550` |
| Observed remote head | `475cec71b21c883a220487aa6e1f12c5231b8695` (pushed 2026-12-01 with user approval) |
| Base | `develop` (branch base `95d0fdc4cc`; `origin/develop` was `11af1ecdd9`, 3 commits ahead, none touching the changed files) |
| Target repository | `CUBRID/cubrid` |
| Operation | `create` (no PR existed for head `CBRD-28550` on 2026-12-01); created as #8889 on 2026-12-02 |
| Proposed title | `[CBRD-28550] Read OOS chunks once when a client fetch retries` |

## Documents

| Field | Value |
| --- | --- |
| Docs task branch | `cbrd-28550-pr` |
| Integration branch | `main` |
| Body | `cbrd-28550/pr-body.md` |
| Context | `cbrd-28550/pr-context.md` |
| Detailed explanation | none (the body stands alone); measurement record `cbrd-28550/measurement.md` is not linked from the body |

## Proposed publication operations

1. Source push: done before preparation (`vk` `CBRD-28550` = SOURCE_COMMIT), approved by the user on 2026-12-01 ("승인합니다. 브랜치를 push하고 cubrid-pr-create로 PR 본문 초안을 만들어 검토 요청해 주세요.").
2. Create a **draft** PR in `CUBRID/cubrid`: base `develop`, head `vimkim:CBRD-28550`, the proposed title, body = `pr-body.md` unchanged.
3. Assign `vimkim`.
4. No reviewer request and no `gh pr ready`; hand the draft PR to `cubrid-pr-flow start --pr <N> --ticket CBRD-28550`, which triggers `/run all` and the self-review gate.

Docs integration into `my-cubrid-docs` `main` is covered by the Tier 1 workflow and is done at preparation time.

## Publication record

Confirmed by the user on 2026-12-02 ("좋아. 실행") after the review handoff.

| Check or operation | Result |
| --- | --- |
| Body fingerprint (SHA-256) before upload | `0cb7a4a0e8e167dc3c1e5570fbfbb64ab31e718097fa10cfe27cac2f04ad59e0` (unchanged since review) |
| Material checker | passed |
| Local source HEAD and `vimkim/cubrid` `CBRD-28550` | both `475cec71b21c883a220487aa6e1f12c5231b8695` |
| Existing PR for head `CBRD-28550` | none |
| Draft PR created | [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889): draft, base `develop`, head `vimkim:CBRD-28550` at SOURCE_COMMIT, proposed title |
| Uploaded body | byte-identical to `pr-body.md` (same SHA-256) |
| Assignee / reviewers | `vimkim` / none requested |
| Hand-off | `cubrid-pr-flow start --pr 8889 --ticket CBRD-28550`: self-review started (attempt 1), Greptile requested, `/run all` posted ([receipt](https://github.com/CUBRID/cubrid/pull/8889#issuecomment-7342022933)), CI watch registered |

## Testcases

No testcase change is required: the new checks are ctest unit tests in the engine repository. The TC Branch Sync
bot will open `tc/pr-<N>` PRs in both testcase repositories; keep them open until the final merge handoff.

## Static check

`cubrid-static-check 95d0fdc4cc 475cec71b2` (2026-12-01):

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged |

Disposition: nothing to fix. `heap_record_replace_oos_oids` CCN 13 → 15 (+2), length +11, below the flag
threshold; `heap_oos_build_record` CCN 15 → 11.

## Evidence

Verification and measurement: [measurement.md](measurement.md). Raw logs stay in the ignored local
`cbrd-28550/evidence/` directory.
