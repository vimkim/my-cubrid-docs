# C++ exception audit

Created: 2026-12-17. Last modified: 2026-12-17 (Asia/Seoul).

This topic covers where C++ exceptions (mainly `std::bad_alloc`) can escape CUBRID's C error-code interfaces, and the catch / exception-safety boundary design used to stop them. Phase 1 covers `src/storage`; phase 2 extends to every engine module. JIRA: Epic [CBRD-29093](https://jira.cubrid.org/browse/CBRD-29093), phase 1 storage Sub-task [CBRD-29094](https://jira.cubrid.org/browse/CBRD-29094) (both created 2026-12-17).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [storage-audit.md](storage-audit.md) | `src/storage` survey at `ee957d8b63`: 80 files, 16 R1 / 7 R2 / 28 R3 / 4 R4 findings, the server's missing exception net, the recommended boundary design, and a PR split. Section 10 revalidates it at `b5d51de261`: C-13 and D-7 withdrawn (R3 becomes 26), the file count corrected to 86 (7 declaration-only headers were unassigned and are now checked clean), one new risk, and the map from the PR split to Sub-tasks CBRD-29094 and CBRD-29116..29124 | 2026-12-17 | 2026-12-17 | Prepare the C++ exception Epic and its first storage Sub-task |

Supporting evidence: [storage-audit-evidence/](storage-audit-evidence/) holds the per-group file:line tables (A bestspace, B heap/OOS, C btree/sort/catalog, D page buffer/file/disk/IO, E engine-wide boundaries) the JIRA duplicate check (`jira-duplicate-check.md`), and the revalidation table at `b5d51de261` (`revalidation-b5d51de261.md`) that substantiate the report.
