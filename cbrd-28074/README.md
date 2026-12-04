# CBRD-28074

A parallel heap scan's SQL trace could show `oos time` larger than the scan's `time` (`gather: row by row`). Follow-up of [CBRD-28011](../cbrd-28011/README.md) review risk R-1.

- PR: to be recorded in [pr-context.md](pr-context.md) after creation (base `develop`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [analysis.md](analysis.md) | Cause, reproduction before/after the fix, fix design and rejected alternatives | 2026-12-04 | 2026-12-04 | Confirm the R-1 risk at runtime and explain the fix |
| [pr-body.md](pr-body.md) | PR body (target `develop`) | 2026-12-04 | 2026-12-04 | Prepare the PR description |
| [pr-context.md](pr-context.md) | Draft context and publication operations | 2026-12-04 | 2026-12-04 | Record PR publication context |
