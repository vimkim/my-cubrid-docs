# CBRD-29071

[LOB] 같은 트랜잭션에서 INSERT한 행의 LOB을 UPDATE한 뒤 롤백하면 LOB 파일 이름이 복원되지 않아 값을 읽을 수 없는 문제.

- JIRA: https://jira.cubrid.org/browse/CBRD-29071

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Engine PR body (Purpose / Implementation / Remarks) | 2026-12-23 | 2026-12-23 | Draft PR description for upload |
| [pr-context.md](pr-context.md) | PR draft context: source commit, target, operations, verification | 2026-12-23 | 2026-12-23 | Resume and audit the PR publication |
| [code-review-pr9462-8ce4faabcf.md](code-review-pr9462-8ce4faabcf.md) | Code review of PR #9462 at `8ce4faabcf`: verdict, runtime probes, TC rulebook check, and older defects found nearby | 2026-12-23 | 2026-12-23 | Record the evidence behind the review comment |
| [code-review-pr9462-c3fda94993.md](code-review-pr9462-c3fda94993.md) | Verification of the minor fixes in PR #9462 at `c3fda94993` | 2026-12-23 | 2026-12-23 | Confirm that the P3 notes are fixed without a new defect |
| [ci-analysis.md](ci-analysis.md) | CI report for CUBRID/cubrid#9462 at head `b11af8d077`, run 51501202227: two `test_shell` failures (CUBRIDQA-1821, CBRD-28420) compared with the merge base `6999c2b130` and the tested base `531e34d0c7`, with the limits of the comparison. Earlier heads are summarized | 2026-12-23 | 2026-12-28 | cubrid-ci-analyze report for the current PR head |
