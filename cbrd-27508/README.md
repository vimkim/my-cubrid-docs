# CBRD-27508

Writeset dependency generation on the master and parallel `applylogdb` replication on the slave, including OOS parallel apply integration.

Related PRs: [CUBRID/cubrid#8052](https://github.com/CUBRID/cubrid/pull/8052) (engine, author `youngjun9072`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr8052-review.md](pr8052-review.md) | Code review of PR #8052 at head `c920798047` (plus `c84d009b22` delta note): confirmed defects `F-01` and `F-02`, merge-blocking source risks `U-01`~`U-04`, cleared OOS checks, and coverage matrix | 2026-11-24 | 2026-11-24 | Review PR #8052 OOS parallel processing and record blocking changes-required evidence |
| [pr8052-rereview.md](pr8052-rereview.md) | Re-review of PR #8052 from `c84d009b22` to head `ba46f59afb`: status of `F-01`, `F-02`, `U-01`~`U-10` (all blocking items resolved), 79 new commits, verdict `no-confirmed-findings` with P3 notes, probes and unit-test evidence | 2026-12-03 | 2026-12-03 | Re-review PR #8052 after the author fixed the changes-required findings |
