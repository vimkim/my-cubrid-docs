# CBRD-28578

OOS 값을 INSERT하다가 새 OOS 페이지를 할당할 때 `pgbuf_fix` NEW_PAGE assertion으로 서버가 종료한다. 원인은 DROP한 OOS 파일에 vacuum이 다시 넣은 bestspace 힌트가 남고, 같은 VFID를 다시 쓰는 새 파일이 그 힌트를 따라가는 것이다. PR #8895의 CI 분석에서 발견했다([../cbrd-28012/ci-analysis-pr8895.md](../cbrd-28012/ci-analysis-pr8895.md)).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Draft PR body for the fix (branch `CBRD-28578`, commit `100f0d65cf`) | 2026-12-03 | 2026-12-03 | Body to upload when the draft PR is created |
| [pr-context.md](pr-context.md) | Source commit, target, authorization, proposed operations, static check and evidence pointers | 2026-12-03 | 2026-12-03 | Resume and audit metadata for the PR body |
