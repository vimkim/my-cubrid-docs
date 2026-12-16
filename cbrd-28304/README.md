# CBRD-28304

[CBRD-28304](https://jira.cubrid.org/browse/CBRD-28304): `restoredb -u`로 다른 위치에 복원할 때 백업 뒤 `addvoldb`로 추가한 볼륨이 로그에 적힌 옛 경로에 만들어지는 문제. Related PRs: [CUBRID/cubrid#9103](https://github.com/CUBRID/cubrid/pull/9103) (engine, author hornetmj), [CUBRID/cubrid-testcases-private-ex#5657](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5657) (shell TC).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [code-review-pr9103-01722a2/report.md](code-review-pr9103-01722a2/report.md) | Code review of #9103 at head `01722a2` and TC #5657 at `3043eff`: no confirmed findings; U-1 (non-durable relocation, crash-window replay of NEWVOL at old path) kept as non-blocking unverified risk; TC notes T-1..T-8; CI failures match the merge-base baseline | 2026-12-12 | 2026-12-12 | Requested first full review (Batch 8 Unit 21) |
| [code-review-pr9103-01722a2/coverage.md](code-review-pr9103-01722a2/coverage.md) | Per-path and per-invariant coverage with reviewer owners and results | 2026-12-12 | 2026-12-12 | Show what each reviewer checked and with which evidence |
| [code-review-pr9103-01722a2/manifest.md](code-review-pr9103-01722a2/manifest.md) | Pinned snapshot, budget mode, models and assignments | 2026-12-12 | 2026-12-12 | Record the review's scope and resources |
| [code-review-pr9103-01722a2/reviewer-recovery/report.md](code-review-pr9103-01722a2/reviewer-recovery/report.md) | Recovery specialist report (R-1, R-2, Q1) | 2026-12-12 | 2026-12-12 | Substantiate the recovery safety facts and U-1 |
| [code-review-pr9103-01722a2/reviewer-systems-storage/report.md](code-review-pr9103-01722a2/reviewer-systems-storage/report.md) | Systems and storage specialist report (S-1..S-4, path-rule probe) | 2026-12-12 | 2026-12-12 | Substantiate the C/storage safety facts |
| [code-review-pr9103-01722a2/reviewer-ha-concurrency/report.md](code-review-pr9103-01722a2/reviewer-ha-concurrency/report.md) | HA, concurrency and entry-point report (H-1..H-3, Q1) | 2026-12-12 | 2026-12-12 | Substantiate HA/concurrency non-applicability and U-1 |
| [code-review-pr9103-01722a2/reviewer-tc-ci/report.md](code-review-pr9103-01722a2/reviewer-tc-ci/report.md) | TC rulebook review and CI attribution against the merge-base baseline | 2026-12-12 | 2026-12-12 | Substantiate the TC verdict and CI attribution |
| [code-review-pr9103-ae1bbd0/report.md](code-review-pr9103-ae1bbd0/report.md) | Delta re-review of engine #9103 at ae1bbd04e09f (614ad776 keeps another volume with the relocated name when undoing a volume creation): no-confirmed-findings | 2026-12-14 | 2026-12-14 | Re-requested review after APPROVE at 01722a21 |
| [code-review-pr9103-ae1bbd0/manifest.md](code-review-pr9103-ae1bbd0/manifest.md) | Pinned SHAs of the delta review | 2026-12-14 | 2026-12-14 | Review identity record |
| [code-review-pr9103-ae1bbd0/reviewers/combined.md](code-review-pr9103-ae1bbd0/reviewers/combined.md) | Combined systems/storage/recovery/HA reviewer report (opus) | 2026-12-14 | 2026-12-14 | Reviewer evidence |
| [pr-9103-delta-review-2.md](pr-9103-delta-review-2.md) | Second delta re-review of engine #9103 at head `1ac2341bd8`: comment reword (resolves N-a), clean develop merges, #9030 and #8879 checked; no confirmed findings | 2026-12-16 | 2026-12-16 | Re-requested review after APPROVE at ae1bbd04 |
