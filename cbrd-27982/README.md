# CBRD-27982

[OOS][VACUUM] Vacuum skips the OOS reclaim of an UPDATE whose MVCCID predates a heap DROP when the new table reuses
the dropped heap file. Related PR: to be created against `CUBRID/cubrid:develop` from `vimkim:CBRD-27982`.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [pr-body.md](pr-body.md) | PR description to upload | 2026-12-04 | 2026-12-04 | Draft PR body for the fix |
| [pr-context.md](pr-context.md) | Source revision, operations, verification evidence, out-of-scope finding | 2026-12-04 | 2026-12-04 | Keep resume data and evidence outside the PR body |
