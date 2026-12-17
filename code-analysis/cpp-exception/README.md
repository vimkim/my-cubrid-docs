# C++ exception audit

Created: 2026-12-17. Last modified: 2026-12-17 (Asia/Seoul).

This topic covers where C++ exceptions (mainly `std::bad_alloc`) can escape CUBRID's C error-code interfaces, and the catch / exception-safety boundary design used to stop them. Phase 1 covers `src/storage`; phase 2 extends to every engine module. The JIRA Epic and the storage Sub-task were still drafts when these documents were written; record their keys here once they are created.

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [storage-audit.md](storage-audit.md) | `src/storage` survey at `ee957d8b63`: 80 files, 16 R1 / 7 R2 / 28 R3 / 4 R4 findings, the server's missing exception net, the recommended boundary design, and a PR split | 2026-12-17 | 2026-12-17 | Prepare the C++ exception Epic and its first storage Sub-task |

Supporting evidence: [storage-audit-evidence/](storage-audit-evidence/) holds the per-group file:line tables (A bestspace, B heap/OOS, C btree/sort/catalog, D page buffer/file/disk/IO, E engine-wide boundaries) and the JIRA duplicate check (`jira-duplicate-check.md`) that substantiate the report.
