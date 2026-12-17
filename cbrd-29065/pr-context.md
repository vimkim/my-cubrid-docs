# CBRD-29065 PR draft context

- Ticket: [CBRD-29065](https://jira.cubrid.org/browse/CBRD-29065) (Sub-task of CBRD-26978)
- Source commit (`SOURCE_COMMIT`): `4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2`
- Source branch: `CBRD-29065`, pushed to the personal fork `vimkim/cubrid` (remote `vk`)
- Base: `develop` (merge base `5c72a93aeeed1fe71a15cfe12c815349552c0ae7`)
- Remote head before publication: branch absent in `vimkim/cubrid`; no PR for head `CBRD-29065` (checked 2026-12-17)
- Target repository: `CUBRID/cubrid`
- Operation: `create` (Draft)
- Proposed title: `[CBRD-29065] Leave and report an OOS chain on a read error at reclaim`
- Body: `cbrd-29065/pr-body.md`; context: `cbrd-29065/pr-context.md`; no separate explanation
- Docs branch: `cbrd-29065-pr-body`, integration branch `main`

## Authorization

Standing instruction in the Stage 2 request of 2026-12-17 (confirmed-issue-flow): "`cubrid-pr-create` 절차로 PR 본문 작성 및 `--draft` PR을 생성해 PR 번호 `#N`을 확정하세요(직접 `gh pr ready`나 리뷰어 요청 금지; 생성 직후 연결된 `CBRD-*` 티켓이 `Confirmed`이고 `Start Analysis` 전이가 가능하면 `Analysis`로 정방향 전이)", followed by `cubrid-pr-flow start`. Pushing the implementation branch is covered by the standing PR push authorization for vimkim's own implementation PRs.

## Proposed operations

1. Push `CBRD-29065` at `SOURCE_COMMIT` to `vimkim/cubrid` (no force).
2. `gh pr create --repo CUBRID/cubrid --draft --base develop --head vimkim:CBRD-29065 --assignee vimkim` with the title and body above.
3. Forward-only JIRA transition `Confirmed` → `Analysis` (`Start Analysis`) when offered.
4. No TC PR changes: the SQL, medium and shell layers have no assigned item (plan §6), so the bot-created `tc/pr-<N>` PRs stay untouched.

## Static check (`cubrid-static-check origin/develop 4eeae1f7a8`)

| Check | New |
| --- | --- |
| cppcheck (high-signal rules) | 0 |
| clang-tidy (bugprone-*) | 0 |
| Duplicated code (PMD CPD) | 0 |
| Function complexity (lizard) | 0 flagged |

The first run at the earlier local commit `87978cad1a` reported `bugprone-branch-clone` at `src/storage/page_buffer.c` (two empty branches in the read path of `pgbuf_claim_bcb_for_fix`). It was fixed by restructuring that path; the commit was amended to `4eeae1f7a8` before any push. `pgbuf_claim_bcb_for_fix` CCN 40 → 44 is below the flag threshold.

## Verification (debug_gcc_unit, dedicated install)

- New tests fail at the engine base and pass with the change: see the PR body Remarks.
- Pre-existing failures at base `5c72a93aee` (same assertion, unchanged tree): `OosVacuumCodePathServer.HeapRecdesGetOosRefsRejectsShortFieldBeforeAnotherAttribute` (line 362) and `OosVacuumCodePathServer.HeapRecdesGetOosRefsRejectsStubFieldPastRecordEnd` (line 384): `heap_recdes_get_oos_refs` returns `-1` where `ER_HEAP_OOS_BAD_INLINE_HEADER` is expected.

## Results (2026-12-17)

- Body fingerprint at publication (SHA-256): `834ac00ca704a6f4c2a94fe607437ff2e714da1ef591f3370d22724fb39659e6`; material checker passed.
- Pushed `CBRD-29065` to `vimkim/cubrid`; remote head `4eeae1f7a8a84903dea95c8f5f8f49e386f0eca2` verified.
- Created Draft PR [CUBRID/cubrid#9315](https://github.com/CUBRID/cubrid/pull/9315) (base `develop`, assignee `vimkim`); uploaded body verified identical.
- JIRA CBRD-29065: `Confirmed` → `Analysis` (`Start Analysis`).
- TC PRs: no TC changes; the `tc/pr-9315` PRs are left untouched.
- Next: `cubrid-pr-flow start --pr 9315 --ticket CBRD-29065`.
