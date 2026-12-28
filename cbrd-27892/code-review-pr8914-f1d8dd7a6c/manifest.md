# Review Manifest: CUBRID/cubrid#8914 (CBRD-27892) at f1d8dd7a6ccd

- **Repository:** `CUBRID/cubrid`
- **Pull Request:** https://github.com/CUBRID/cubrid/pull/8914 (`[CBRD-27892] Keep the file of a BFILE/CFILE in the column directory of its table so that a later DDL does not lose it`, author `hornetmj`)
- **Comparison Mode:** PR merge-base to head (`git diff 60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7 f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1`)
- **Base SHA:** `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7` (`develop`)
- **Merge-Base SHA:** `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7`
- **Head SHA:** `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1` (`CBRD-27892-lob-column-dir`)
- **Diff Stats:** 20 files, +1076 / -88
- **Patch SHA-256:** `c97ebf060efdb411177bf30c10e6ba4a53653ce7e6d2d5ee61b305f9e10334f8`
- **Previous Reviewed Snapshot:** base `bb59e59b4f2906847434e6340507b5b8185ca310`, head `3afbd7dbb4caca8eb44755a009ca82c2d128ca32` (`CHANGES_REQUESTED` due to U1)
- **Snapshot Time:** `2026-12-28T05:51:00Z` (`2026-12-28T14:51:00+09:00` KST)
- **Worktree (Read-Only):** `/home/vimkim/gh/cb/CBRD-27892`
- **Run Directory:** `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c`

## Policies & References

- `/home/vimkim/my-cubrid/CUBRID.md`
- `/home/vimkim/.agents/skills/cubrid-code-review/SKILL.md`
- `/home/vimkim/.agents/skills/cubrid-code-review/references/reviewers.md`
- `/home/vimkim/.agents/skills/cubrid-code-review/references/budget.md`
- `/home/vimkim/.agents/skills/cubrid-code-review/references/report.md`
- `/home/vimkim/.agents/skills/cubrid-code-review/references/pr-publication.md`
- `/home/vimkim/gh/my-cubrid-skills/cubrid-common/references/cubrid-vimkim.md`
- Prior review artifacts: `/home/vimkim/gh/my-cubrid-docs/cbrd-27892/code-review-pr8914-3afbd7d/report.md`

## Budget & Allocation

- **Mode:** Bounded (default; no explicit absolute budget supplied by user; no hard spending cap enforced by harness; overshoot is possible).
- **Target per Reviewer:** Finite scope as assigned below, target ~120 tool calls, checkpoint before budget ends.
- **Total Envelope:** 4 specialist reviewers + coordinator static check, debug build, runtime probes, adjudication, and publication reservation.

## Planned Agents & Assignments

| Role | Model | Scope | Report Path | Writer | Verification Ownership |
| --- | --- | --- | --- | --- | --- |
| Concurrency & Workspace | `Gemini Neon (XHigh)` | `src/object/object_template.c`, `src/transaction/locator_cl.c`; Shared Challenge Q1 (U1 fix, ABA pointer reuse, lock/dirty/class update) | `reviewer-concurrency/report.md` | reviewer | Source trace + coordinator runtime replay |
| Recovery & LOB Lifecycle | `Gemini Neon (XHigh)` | `src/object/elo.{c,h}`, `src/compat/db_elo.c`, `src/storage/heap_file.c` (`heap_attrinfo_set_uninitialized`, `heap_lob_*`, `heap_relocate_*`, `heap_object_relocate_lobs`), `src/transaction/transaction_transient.{cpp,hpp}`, `src/storage/es_posix.{c,h}`; Shared Challenge Q2 | `reviewer-recovery/report.md` | reviewer | Source trace + coordinator runtime replay |
| Storage & OOS/Internal LOB | `Gemini Neon (High)` | `src/transaction/locator_sr.c` (`locator_finalize_oos_record`, `locator_resolve_internal_lob_dml_slots`, `xlocator_relocate_lobs`), `src/storage/heap_file.c` (`heap_prepare_record_keep_header`, `heap_relocate_*`, `heap_object_relocate_lobs`, `heap_lob_owner_class`, `heap_attrvalue_copy_lob`); Shared Challenge Q2 | `reviewer-storage/report.md` | reviewer | Source trace + coordinator runtime replay |
| Systems, Protocol & HA/DDL | `Gemini Hydrogen (High)` | `src/base/xserver_interface.h`, `src/communication/network*`, `src/query/execute_schema.c`, `src/storage/es_posix.{c,h}`, `src/object/elo.c` (alloc/error), `src/object/object_template.c` (Shared Challenge Q1), HA/log applier consistency | `reviewer-systems/report.md` | reviewer | Source trace + coordinator static check / runtime replay |
