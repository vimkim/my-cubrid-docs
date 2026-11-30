# Review Manifest: CUBRID/cubrid#8849 (CBRD-28268)

- **Repository:** `CUBRID/cubrid`
- **PR:** `#8849` — `[CBRD-28268] Check OOS threshold before createdb -r removes the old DB`
- **PR URL:** https://github.com/CUBRID/cubrid/pull/8849
- **Ticket:** `CBRD-28268` (https://jira.cubrid.org/browse/CBRD-28268)
- **Request:** Self-review gate (`cubrid-code-review`, attempt 1) for `CUBRID/cubrid#8849` at pinned head `fbfea07d6c00227fa1d9d78ddbf675567862e697`.
- **Comparison Mode:** Merge-base to head (`git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e fbfea07d6c00227fa1d9d78ddbf675567862e697`)
- **Base SHA (`origin/develop`):** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Head SHA:** `fbfea07d6c00227fa1d9d78ddbf675567862e697`
- **Merge-base SHA:** `26c69b7c6962fc56f69a7273a6b2fb225e1a030e`
- **Snapshot Time:** `2026-11-30T21:48:20+09:00` (`Asia/Seoul`)
- **Local Checkout:** `/home/vimkim/gh/cb/CBRD-28268-pr-8849` (clean, checked out at `fbfea07d6c00227fa1d9d78ddbf675567862e697`)
- **Changed Files (9 files, +137/-11):**
  - `src/storage/heap_file.c` (+54/-8)
  - `src/storage/heap_file.h` (+1/-0)
  - `src/storage/slotted_page.c` (+13/-1)
  - `src/storage/slotted_page.h` (+1/-0)
  - `src/storage/storage_common.c` (+16/-1)
  - `src/storage/storage_common.h` (+1/-0)
  - `src/transaction/boot_sr.c` (+8/-0)
  - `unit_tests/oos/CMakeLists.txt` (+8/-0)
  - `unit_tests/oos/scripts/test_oos_trigger_threshold.sh` (+35/-1)

## Applicable Policy and Specification Paths
- `/home/vimkim/my-cubrid/CUBRID.md`
- `/home/vimkim/gh/my-cubrid-skills/cubrid-common/references/cubrid-vimkim.md`
- `/home/vimkim/gh/cb/CBRD-28268-pr-8849/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-28268-pr-8849/src/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-28268-pr-8849/src/storage/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-28268-pr-8849/src/transaction/AGENTS.md`
- `/home/vimkim/gh/cb/CBRD-28268-pr-8849/unit_tests/oos/AGENTS.md`
- Specification: No separate design spec document; requirements are captured in JIRA `CBRD-28268`, PR #8849 description, and prior commit `a09a504592` (`CBRD-28062`).

## Budget and Resource Allocation
- **Budget Mode:** `bounded` (default; no explicit user token/currency ceiling supplied).
- **Enforcement Mechanism:** `none` (prompt scope and target instructions only; no hard cumulative cap enforced by harness; overshoot is possible).
- **Telemetry:** Account-wide telemetry and per-agent token attribution are unavailable in this harness.
- **Total Envelope:** 2 specialist reviewers + coordinator reservation for `debug_gcc` build/install, `cubrid-static-check`, `ctest`, targeted runtime probes, adjudication, publication, and `verdict.json` handoff.
- **Role Scaling:** Reduced from 5 to 2 specialists (`systems-boot` and `storage-oos-recovery`) because the change has zero lock/latch/atomic/WAL/recovery-index/replication footprint; Concurrency, Recovery, and HA non-applicability are explicitly verified by `storage-oos-recovery`.
- **Model Selection & Diversity:** Both specialists run as read-only `research` subagents via `invoke_subagent` (`swarm` is restricted to `/swarm` sessions). `systems-boot` uses `Model: "pro"` and `storage-oos-recovery` uses `Model: "inherit"`. Reduced cross-vendor diversity (no Claude arm) is recorded as a review limitation.

## Planned Agents & Ownership
| Agent | Tool / Mode | Model | Assigned Scope | Report Path | Writer |
|---|---|---|---|---|---|
| `systems-boot` | `invoke_subagent` (`research`, read-only) | `pro` | `src/transaction/boot_sr.c`, `src/storage/storage_common.{c,h}`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/scripts/test_oos_trigger_threshold.sh`, callers (`util_sa.c`, `boot_cl.c`, `db_admin.c`, `network_interface_sr.cpp`, `system_parameter.c`) | `reviewers/systems-boot.md` | Coordinator saves verbatim final text |
| `storage-oos-recovery` | `invoke_subagent` (`research`, read-only) | `inherit` | `src/storage/heap_file.{c,h}`, `src/storage/slotted_page.{c,h}`, `src/storage/storage_common.{c,h}`, threshold callers & other DB utilities; Concurrency/Recovery/HA non-applicability audit | `reviewers/storage-oos-recovery.md` | Coordinator saves verbatim final text |
| Coordinator | Main agent | Gemini 4 Neon (High) | `cubrid-build` (`debug_gcc`), `cubrid-static-check`, `ctest`, disposable runtime probes, adjudication, `my-cubrid-docs` publication, PR comment, `verdict.json` | `report.md`, `coverage.md` | Coordinator |
