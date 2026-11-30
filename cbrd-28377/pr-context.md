# CBRD-28377 PR draft context

Not uploaded material. Resume metadata for `cubrid-pr-create`.

| Field | Value |
| --- | --- |
| Ticket | [CBRD-28377](https://jira.cubrid.org/browse/CBRD-28377) |
| Source commit | `ebdd0f0462ab32312d897805c09c207dfde550d3` (single commit on base) |
| Source repository / branch | `vimkim/cubrid` (`vk`) / `CBRD-28377` |
| Observed remote head | none at preparation (checked 2026-11-25); after the approved push: `ebdd0f0462ab32312d897805c09c207dfde550d3` |
| Base | `CUBRID/cubrid` `develop` at `ca39c2c6a48df0bbc689c4d8b8d640113bb87d3e` |
| Target repository | `CUBRID/cubrid` |
| Operation | `create` (done: [CUBRID/cubrid#8757](https://github.com/CUBRID/cubrid/pull/8757), draft) |
| Proposed title | `[CBRD-28377] Defer OOS notification reclaim on a timed-out wait` |
| Body | `cbrd-28377/pr-body.md` |
| Detailed explanation | `cbrd-28377/verification.md` (not linked from the body) |
| Docs branch | `docs/cbrd-28377`, integrated into `main` |

## Proposed publication operations (approved 2026-11-26)

1. `git push vk CBRD-28377` (new branch on the personal fork).
2. Create a **draft** PR `vimkim:CBRD-28377` → `CUBRID/cubrid:develop` with the title above and `pr-body.md` as the body, assigned to `vimkim`.
3. After the PR exists: TC Branch Sync creates `tc/pr-<N>` PRs. No TC change is expected (the change adds unit tests only); keep those TC PRs open until the merge handoff.
4. Trigger CUBRID CI once (`/run`) through `cubrid-ci-trigger`, wait, and report.
5. JIRA `Confirmed -> Develop` transition.

The user approved steps 1, 2, 4 (as `/run all`) and 5 on 2026-11-26, in the session after the stop gate.

## Execution record (2026-11-26)

| Operation | Result |
| --- | --- |
| Source push | `git push -u vk CBRD-28377`; remote head verified `ebdd0f0462ab32312d897805c09c207dfde550d3` |
| Draft PR | [CUBRID/cubrid#8757](https://github.com/CUBRID/cubrid/pull/8757): draft, `vimkim:CBRD-28377` → `develop`, assignee `vimkim`, title as proposed. Published body equals `pr-body.md` (SHA-256 `194ad690740114bf...`) |
| TC Branch Sync | [cubrid-testcases#4476](https://github.com/CUBRID/cubrid-testcases/pull/4476), [cubrid-testcases-private-ex#5169](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5169) (draft). Baseline check PASS in both. No TC change needed; keep open until the merge handoff |
| CI | `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8757#issuecomment-7179436351), 2026-11-26T01:06:18Z) → [gha-ci run 45733438019](https://github.com/CUBRID/cubrid/actions/runs/45733438019) attempt 1; `cubrid-ci-watch` request #110 |
| JIRA | CBRD-28377 `Confirmed` → `Develop` (`Start Develop`), verified |
| CI result | Run 45733438019 attempt 1 finished 2026-11-26T02:10:48Z: **failure**. `build (debug)`, `build (release)`, `test_sql`, `test_medium` and `test_sql_by_cci` passed. `test_shell` failed on 6 shards (07, 24, 31, 34, 37, 44), 1 failed case each. Not analyzed yet. No rerun, per the user's instruction |

## Static check (cubrid-static-check `ca39c2c6a4..52bf95f21e`)

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 1 flag: `oos_reclaim_notified_chains` CCN 16 → 21 |

Disposition: the flag comes from the two deferral branches (unpack and reclaim). The classification lives in `oos_reclaim_error_is_transient ()` and the error setting in `oos_reclaim_defer_notification ()`, so each branch is one condition and one call. Accepted. The later review fixes (`ebdd0f0462`) did not touch that function.

## Decisions to confirm with the owner

- REMOVE / eager postpone path keeps fail-stop on -1123 (see `verification.md`, "Postpone path policy").
- OOS-CONTEXT §4 and OOS-ADR-0008 decision 3 need the wording amendment proposed in `verification.md`, "Spec conformance".

## Refresh and second CI run (2026-11-26, approved)

| Operation | Result |
| --- | --- |
| Engine rebase | onto `origin/develop` `6f5ac7a9f9` → `8c74d7d77f1daad72319e7352f600928e0a1616f`, no conflicts; focused OOS ctests 10/10 pass; pushed with `--force-with-lease` over `ebdd0f0462` |
| TC sync | `develop` merged into `tc/pr-8757` (public `d95657648`, private-ex `8587932ac`), no force; `cubrid-pr-tc-base-check --pr 8757` PASS |
| CI | `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8757#issuecomment-7187927501)) → [gha-ci run 45791640273](https://github.com/CUBRID/cubrid/actions/runs/45791640273); `cubrid-ci-watch` #120 |
| CI result | builds, `test_sql`, `test_medium`, `test_sql_by_cci` pass. `test_shell` fails 30 cases, none from this PR: 29 are in the directories that private-ex TC `e47c3ae1d` (CBRD-24777) changed while its engine PR CUBRID/cubrid#8538 is still open, and they fail on PR #8632 and #8654 in the same window; 1 is `cbrd_25637_recovery.sh`, which fails on every PR since 2026-11-26T06:43Z (CBRD-25637 engine not on `develop`). `cbrd_27780.sh` did not fail |

## Refresh #2 and third CI run (2026-11-28, approved)

| Operation | Result |
| --- | --- |
| Engine rebase | onto `origin/develop` `08f8185500` (includes #8538 CBRD-24777 and #8693 CBRD-28257) → `7bd8bb33e91e`. One conflict: `develop` took -1423 for `ER_LOG_RESTORE_INCOMPLETE` (CBRD-28047, `ddc3e8b38d`). `ER_VACUUM_OOS_RECLAIM_DEFERRED` is now -1424 and `ER_LAST_ERROR` -1425, with the en_US/ko_KR messages renumbered. Build ok, focused OOS ctests 10/10. Pushed with `--force-with-lease` over `8c74d7d77f` |
| TC sync | `develop` merged into `tc/pr-8757` (public `f213797a5`, private-ex `5bdb776d7`), no force; `cubrid-pr-tc-base-check --pr 8757` PASS |
| CI | `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8757#issuecomment-7235712937)) → [gha-ci run 46119612530](https://github.com/CUBRID/cubrid/actions/runs/46119612530); `cubrid-ci-watch` #124 |
| CI result | **success** (2026-11-28T07:54:41Z): `build (debug)`, `build (release)`, `test_shell`, `test_sql`, `test_medium`, `test_sql_by_cci` all pass |

## Body revision r2 (published 2026-11-28)

The published body (`cbrd-28377/pr-body.md`) says error code -1423. After refresh #2 the code is -1424. `cbrd-28377/pr-body-r2.md` changes only that number. Approved 2026-11-28 and published with `gh pr edit 8757 --repo CUBRID/cubrid --body-file cbrd-28377/pr-body-r2.md`. Before the write the live body equalled `pr-body.md` (SHA-256 `194ad690740114bf...`). After it the live body equals `pr-body-r2.md` (SHA-256 `1c723df6130e2c85...`). Title unchanged, still draft, head `7bd8bb33e9`.

## Ready for review (2026-11-28, approved)

After the CI success was reported, the user approved it. `gh pr ready 8757` moved the PR out of draft at head `7bd8bb33e9`. GitHub requested the code owners of the changed files: `hornetmj` (`src/storage/`, `src/query/vacuum.*`) and `beyondykk9` (`src/base/`, `src/query/`). No other reviewer was added. Review state: `REVIEW_REQUIRED`. TC PRs stay open until `/cubrid-pr-merge 8757`.

## Refresh #3 and fourth CI run (2026-11-30, approved)

| Operation | Result |
| --- | --- |
| Trigger | PR became `CONFLICTING`: `develop` `0e1c852d54` (CBRD-28363, #8755) took -1424 for `ER_AU_PASSWORD_NOT_ALLOWED`. The user approved "충돌 해결하고 다시 run all 하자" |
| Engine rebase | onto `origin/develop` `34bd8f14c9` → `12eba5ead4ea`. `ER_VACUUM_OOS_RECLAIM_DEFERRED` is now -1425 and `ER_LAST_ERROR` -1426, with the en_US/ko_KR messages renumbered. `git range-diff` shows only the renumber. Build ok, focused OOS ctests 10/10. Pushed with `--force-with-lease` over `7bd8bb33e9` |
| Review after push | `hornetmj` approval stays (`reviewDecision=APPROVED`); `beyondykk9` pending |
| TC sync | `develop` merged into `tc/pr-8757` (public `64c38c25c`, private-ex `f8575a07b`), no force; `cubrid-pr-tc-base-check --pr 8757` PASS |
| CI | `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8757#issuecomment-7269380361), 2026-11-30T05:07:48Z); [gha-ci run 46357534303](https://github.com/CUBRID/cubrid/actions/runs/46357534303); `cubrid-ci-watch` #136 |
| CI result | **failure** (2026-11-30T06:53Z): builds, `test_shell`, `test_medium` pass. `test_sql` fails 1 case, `sql/_36_guava/cbrd_28206/cases/cbrd_28206.sql` (shard 09); `test_sql_by_cci` fails shard 09 too (presumably the same case, not checked). Not from this PR: TC `8054e1c81` (CBRD-28206) reached `develop` at 14:04:21 KST and came into `tc/pr-8757` with the TC sync, but its engine fix `12fd5458b2` (#8676, 14:05:05 KST) is after the rebase base `34bd8f14c9` (13:59 KST), so the PR head lacks it. `cubrid-tcr unblock`: UNCLASSIFIED |

## Body revision r3 (published 2026-11-30)

`cbrd-28377/pr-body-r3.md` changes only the error code -1424 → -1425 in r2. Approved 2026-11-30 ("게시하자.") and published with `gh pr edit 8757 --repo CUBRID/cubrid --body-file cbrd-28377/pr-body-r3.md`. Before the write the live body equalled `pr-body-r2.md` (SHA-256 `1c723df6130e2c85...`). After it the live body equals `pr-body-r3.md` (SHA-256 `a02150d69d4ee2e5...`). Title unchanged, still ready for review, head `12eba5ead4`.

## JIRA Analysis record (2026-11-30, approved)

Response to Joon Min's comment [4779384](https://jira.cubrid.org/browse/CBRD-28377?focusedCommentId=4779384&page=com.atlassian.jira.plugin.system.issuetabpanels%3Acomment-tabpanel#comment-4779384), which asked for the chosen approach, the postpone path policy and the fault injection results.

| Operation | Result |
| --- | --- |
| Description | `cbrd-28377/CBRD-28377-description-r2.md` published with `cubrid-jira update --yes`: "이슈 수행 방안" filled in and a new "Analysis 결정" section. The live description equals the source after the renderer's escapes are normalized |
| Comment | `cbrd-28377/CBRD-28377-comment-analysis.md` posted as comment 4779672 |

## Refresh #4 and fifth CI run (2026-11-30, approved)

| Operation | Result |
| --- | --- |
| Trigger | Run 46357534303 failed on `cbrd_28206.sql` (TC/engine skew). The user approved a refresh |
| Engine rebase | Engine and TC `develop` fetched together at 07:21Z. Rebased onto `origin/develop` `0a979baeaf` (includes #8676 CBRD-28206) → `c33d6a5900`, no conflict, `git range-diff` `=`, error code still -1425. Build ok, focused OOS ctests 10/10. Pushed with `--force-with-lease` over `12eba5ead4` |
| TC sync | `develop` from that same fetch merged into `tc/pr-8757`: public `4b430a164`, private-ex already current (`f8575a07b`). New public TC commit CBRD-28471 has its engine commit `d8ba77aa36` in the head. `cubrid-pr-tc-base-check --pr 8757` PASS |
| CI | `/run all` ([comment](https://github.com/CUBRID/cubrid/pull/8757#issuecomment-7271698776), 2026-11-30T07:24:32Z) → [gha-ci run 46373485937](https://github.com/CUBRID/cubrid/actions/runs/46373485937); `cubrid-ci-watch` #142 |
| CI result | **success** (2026-11-30T10:55:32Z): `build (debug)`, `build (release)`, `test_shell`, `test_sql`, `test_medium`, `test_sql_by_cci` all pass. Review: `hornetmj` APPROVED, `beyondykk9` pending. "Check TC PRs" red while the TC PRs stay open |

## Final merge handoff (2026-11-30, `/cubrid-pr-merge 8757`)

The user waived `beyondykk9` (no review) by name; `hornetmj` APPROVED. Plan fingerprint `d5b14bf4e156784c`, confirmed by the user.

| Step | Result |
| --- | --- |
| CUBRID/cubrid-testcases#4476 | closed (0 files changed) |
| CUBRID/cubrid-testcases-private-ex#5169 | closed (0 files changed) |
| TC Merge Gate / Check TC PRs | rerun passed |
| CUBRID/cubrid#8757 | squash-merged 2026-11-30T11:57:54Z as `26c69b7c69` |

Cleanup (`pr-final-merge-handoff cleanup --pr 8757 --jira-resolve-fixed`) previewed only; not applied.
