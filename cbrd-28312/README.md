# CBRD-28312

[CBRD-28312](https://jira.cubrid.org/browse/CBRD-28312): [OOS] 서버 측 INSERT·UPDATE가 행마다 레코드 버퍼와 OOS 부가 자료를 glibc malloc/free로 할당·해제한다. Parent: [CBRD-26978](https://jira.cubrid.org/browse/CBRD-26978). Related PR: [CUBRID/cubrid#9033](https://github.com/CUBRID/cubrid/pull/9033) (Draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [alloc-benchmark.md](alloc-benchmark.md) | Release A/B measurement and LBR profile attribution of per-row allocation cost on `ed394047b5` | 2026-11-23 | 2026-11-23 | Record the evidence behind registering CBRD-28312 |
| [after-benchmark.md](after-benchmark.md) | After-implementation A/B `perf stat`, LBR attribution, concurrency, and test ledger comparing `e228a2a9d0` vs `2a3afdeaf9` | 2026-12-08 | 2026-12-08 | Substantiate allocation elimination and DML performance after implementing CBRD-28312 |
| [pr-body.md](pr-body.md) | Korean PR description for `CUBRID/cubrid` draft PR | 2026-12-08 | 2026-12-08 | Provide reviewed PR body text for CBRD-28312 |
| [pr-context.md](pr-context.md) | Source commit, validation notes, and PR creation metadata for CBRD-28312 | 2026-12-08 | 2026-12-08 | Track draft PR creation and verification state |
