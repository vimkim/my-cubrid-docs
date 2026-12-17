# CBRD-27508

Writeset dependency generation on the master and parallel `applylogdb` replication on the slave, including OOS parallel apply integration.

Related PRs: [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052) (engine, author `youngjun9072`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr8052-review.md](pr8052-review.md) | Code review of PR #8052 at head `c920798047` (plus `c84d009b22` delta note): confirmed defects `F-01` and `F-02`, merge-blocking source risks `U-01`~`U-04`, cleared OOS checks, and coverage matrix | 2026-11-24 | 2026-11-24 | Review PR #8052 OOS parallel processing and record blocking changes-required evidence |
| [pr8052-rereview.md](pr8052-rereview.md) | Re-review of PR #8052 from `c84d009b22` to head `ba46f59afb`: status of `F-01`, `F-02`, `U-01`~`U-10` (all blocking items resolved), 79 new commits, verdict `no-confirmed-findings` with P3 notes, probes and unit-test evidence | 2026-12-03 | 2026-12-03 | Re-review PR #8052 after the author fixed the changes-required findings |
| [pr8052-rereview2.md](pr8052-rereview2.md) | Second re-review of PR #8052 from approved head `ba46f59afb` to head `3f60cb2ded` (17 author commits, 15 develop merges): confirmed `F-03` (P2, applied-tx marker LZ4 buffer leak, reproduced against libcubridcs) and `F-04` (P3, CBRD-28762 hidden-referencer regression in `78bad79ce5`), P3 notes, unverified risks `U-11`~`U-14`, verdict `changes-required` | 2026-12-17 | 2026-12-17 | Re-review PR #8052 after re-request and decide APPROVE or REQUEST_CHANGES for head `3f60cb2ded` |
