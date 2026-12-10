# CBRD-28276

Vacuum runs an interrupted log block again after a wait that doubles from 1 second up to 5 minutes, and logs fewer repeated "is interrupted" lines (PR-1: items 1 and 2A of the ticket).

Related PRs: [CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124) (engine, Draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | Body of the engine Draft PR, uploaded as is | 2026-12-10 | 2026-12-10 | Publish the PR description |
| [pr-context.md](pr-context.md) | Authorization, design summary, verification evidence and execution record of PR-1 | 2026-12-10 | 2026-12-10 | Resume and audit the PR publication |
| [code-review.md](code-review.md) | Self-review of PR #9124 at head 16a127e313: verdict changes-required (F1: bad_alloc in the retry schedule strands a block), minor test/log items, TC PR check | 2026-12-10 | 2026-12-10 | Record the cubrid-pr-flow code review and its evidence |
| [code-review-round2.md](code-review-round2.md) | Round-2 self-review of PR #9124 at head d4ef610062: F1 fixed and verified, verdict no-confirmed-findings (blocking 0), three P3 items (release -Werror and ASan breaks in the new schedule test, out-of-memory fallback timing), TC PR check | 2026-12-10 | 2026-12-10 | Record the cubrid-pr-flow round-2 delta review and its evidence |
| [code-review-round3.md](code-review-round3.md) | Round-3 self-review of PR #9124 at head accadd7daf: N1, N2 and N3(b) fixed, verdict no-confirmed-findings (blocking 0), one carried P3 (early reruns of state-less blocks in the OOM fallback), TC PR check | 2026-12-10 | 2026-12-10 | Record the cubrid-pr-flow round-3 delta review and its evidence |
