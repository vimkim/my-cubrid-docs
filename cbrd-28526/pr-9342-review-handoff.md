# Review Handoff: CUBRID/cubrid#9342 (`CBRD-28526`)

## 1. Goal and Reason This Review Stopped

- **Goal:** Full `cubrid-code-review` of [CUBRID/cubrid#9342](https://github.com/CUBRID/cubrid/pull/9342) (`CBRD-28526`).
- **Reason for stopping with follow-up required:** Confirmed blocking defect `F-01` (`P1`, Level 5 reproduced) and two material unverified P2 risks (`R-01` Level 4 disassembly, `R-02` Level 3 source proof) require source changes and delta re-review before merge. Formal GitHub review `REQUEST_CHANGES` submitted for snapshot `531e34d0c71abac31ded256dacf687871d9913be` -> `a8f6fe54857f6403cb355fa686904ca7c223f7a6`.

## 2. Pinned Snapshot Identity

- **Repository:** `CUBRID/cubrid`
- **PR:** https://github.com/CUBRID/cubrid/pull/9342
- **Comparison mode:** `merge-base..head`
- **Base = Merge-base SHA:** `531e34d0c71abac31ded256dacf687871d9913be`
- **Head SHA:** `a8f6fe54857f6403cb355fa686904ca7c223f7a6`

## 3. Artifact, Policy, and Specification Locations

- **Published report (durable):** `cbrd-28526/pr-9342-review.md` (`my-cubrid-docs` `main`)
- **Published coverage (durable):** `cbrd-28526/pr-9342-review-coverage.md` (`my-cubrid-docs` `main`)
- **Published handoff (durable):** `cbrd-28526/pr-9342-review-handoff.md` (`my-cubrid-docs` `main`)
- **Policies:** `AGENTS.md`, `src/AGENTS.md`, `src/storage/AGENTS.md`, `src/transaction/AGENTS.md`

## 4. Confirmed Findings and Unresolved Questions

| ID | Priority | Status | Summary & Required Action |
|---|---|---|---|
| `F-01` | `P1` | **Confirmed (Level 5)** | `pgbuf_flush_with_wal ()` and `pgbuf_invalidate_all ()` inspect `er_errid ()` and call `er_clear ()` without isolating a retry error stack frame (`er_stack_push ()` / `pop ()`), wiping caller errors on retry success (Mode A) and skipping retry when `ER_INTERRUPTED` is active (Mode B, crashing `file_rv_destroy ()`). |
| `R-01` | `P2` | **Material risk (Level 4 disassembly, no TSan/ARM64 run)** | `pgbuf_block_bcb ()` (`PGBUF_LATCH_FLUSH`) reads `resume_status` (`8078`) and `flush_wait_error` (`8112`) unlocked, racing with `pgbuf_wake_flush_waiters ()` (`12309` outside `th_entry_lock`) -> `pgbuf_wakeup_uncond ()` (`12938-12939`) after an interrupt wakeup. Fix by reading/writing `flush_wait_error` under `th_entry_lock`. |
| `R-02` | `P2` | **Material risk (Level 3 source, no SA runtime run)** | `pgbuf_flush_seq_list ()` (`5341`) calls unconditional `er_clear ()`, which wipes caller errors in `SA_MODE` when `log_sysop_abort ()` -> `log_sysop_end_final ()` (`log_manager.c:4166`) calls `logpb_checkpoint ()` without `er_stack_push ()`. |
| `M-01..M-03` | `P3` | Minor notes (non-blocking) | `boot_sr.c:6669` missing `er_clear ()`; `pgbuf_invalidate_all ()` transient error overwrite and retry-gap skip. |
| `PRE-01..PRE-03` | Pre-existing | Out of PR blame | `page_buffer.c:5285` unlocked debug assert; `overflow_file.c` `OVERFLOW_DO_FLUSH` unfix leak; `pgbuf_invalidate ()` unfix-on-error leak. |

## 5. Inspected Scope and Remaining Work

- **Inspected at `a8f6fe54857f`:** All 9 modified files (`page_buffer.c`, `heap_file.{c,h}`, `overflow_file.{c,h}`, `tde.c`, `thread_entry.{hpp,cpp}`, `boot_sr.c`) and callers in `file_manager.c`, `disk_manager.c`, `double_write_buffer.cpp`, `log_manager.c`, `log_page_buffer.c`, `log_recovery.c`, `error_manager.c`.
- **Remaining after author pushes a fix commit:**
  1. Re-pin new `(base_sha, head_sha)` and review delta hunks plus all callers of `pgbuf_flush_with_wal ()`, `pgbuf_invalidate_all ()`, `pgbuf_flush_seq_list ()`, and `pgbuf_block_bcb ()` (`PGBUF_LATCH_FLUSH`).
  2. Re-run Probe A and Probe B against the new head to verify `F-01` is resolved (`er_errid ()` preserved on retry success; retry executes when `ER_INTERRUPTED` is active).
  3. Verify `R-01` synchronization under `th_entry_lock` (ideally with a TSan test or disassembly check) and `R-02` `er_stack_push ()` isolation.
  4. Optional: inspect runtime behavior of `pgbuf_invalidate_all ()` retry and TC PR #5958 (`cbrd_28526`).

## 6. Next Commands and Environment

- Build in an isolated worktree (`debug` + `release` `-Werror`) and run `cubrid-static-check <new-base> <new-head>`.
- Run `csql -S` probes with `double_write_buffer_size=0`, `stored_procedure=no`, and an isolated `CUBRID` + `CUBRID_DATABASES` scratch path.

## 7. Remaining Budget Status

- Initial review envelope consumed for snapshot `a8f6fe54857f`. Re-review of the author's fix commit requires a new bounded allocation (focused delta + targeted replay rather than a full 4-agent re-survey unless scope expands).

## 8. Proposed Focused Assignments for Re-Review

1. **Systems / Error-Context Seat:** Verify `F-01` (`er_stack_push`/`pop` OOM & `ER_INTERRUPTED` handling in `pgbuf_flush_with_wal ()`, `pgbuf_invalidate_all ()`) and `R-02` (`SA_MODE` `log_sysop_end_final ()`), plus replay Probe A & Probe B.
2. **Concurrency Seat:** Verify `R-01` (`th_entry_lock` coverage of `flush_wait_error` and `resume_status` in `pgbuf_wake_flush_waiters ()` and `pgbuf_block_bcb ()`), plus `objdump` / TSan verification.

## 9. Completion Conditions

- Re-review can issue `no-confirmed-findings` / `APPROVE` once `F-01`, `R-01`, and `R-02` are fixed and verified at the new head SHA without introducing regressions into checkpoint folding or `pgbuf_flush_with_wal ()` callers.

**Resumable request:** Run `cubrid-code-review` on `CUBRID/cubrid#9342` at its new head SHA after fixes for `F-01`, `R-01`, and `R-02`, starting from `cbrd-28526/pr-9342-review.md` and `cbrd-28526/pr-9342-review-handoff.md` and verifying `F-01`, `R-01`, `R-02`, and affected callers.
