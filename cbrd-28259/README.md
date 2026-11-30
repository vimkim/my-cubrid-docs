# CBRD-28259: server-side loaddb loads partitions with batch inserts

Restores the batch multi-row insert for `loaddb -C` into a partition, lost when the OOS
per-row pruning path (CBRD-27089) met the root-load rejection of CBRD-27441. PR: [CUBRID/cubrid#8839](https://github.com/CUBRID/cubrid/pull/8839) (draft).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description (Korean) with release performance results | 2026-11-30 | 2026-11-30 | Draft PR body for review and upload |
| [pr-context.md](pr-context.md) | PR draft context and publication record | 2026-11-30 | 2026-11-30 | Resume and audit PR publication |
