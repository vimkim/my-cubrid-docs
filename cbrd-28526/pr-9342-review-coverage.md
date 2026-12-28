# Coverage: Code Review of CUBRID/cubrid#9342 (`CBRD-28526`)

Comparison: `CUBRID/cubrid#9342` (`531e34d0c71abac31ded256dacf687871d9913be` -> `a8f6fe54857f6403cb355fa686904ca7c223f7a6`). Main findings and verification outputs are in `pr-9342-review.md` (`report.md`).

## Changed Paths

| Path / Hunk | Owner(s) | Invariant | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `src/thread/thread_entry.hpp`, `src/thread/thread_entry.cpp` (`flush_wait_error`) | Systems, Concurrency | Init, reuse reset, happens-before publication | Source + `objdump` | **`R-01` (`CONC-1`, P2)** | Synchronize under `th_entry_lock` |
| `src/storage/page_buffer.c`: `pgbuf_block_bcb ()` (`PGBUF_LATCH_FLUSH`), `pgbuf_wake_flush_waiters ()`, `pgbuf_assign_flushed_pages ()`, `pgbuf_bcb_flush_with_wal ()` | Concurrency, Systems, Storage | Error propagation, `fileio_get_volume_label` NULL safety, `er_errid ()` retention, `ASYNC_FLUSH_REQ` assert | Source + `objdump` | **`R-01` (`CONC-1`, P2)**; label & `er_errid` safe | Fix `R-01` + TSan check |
| `src/storage/page_buffer.c`: `pgbuf_flush_seq_list ()` | Recovery, Concurrency, Systems | `chkpt_smallest_lsa` fold, `<= flush_upto_lsa`, `flush_idx++` termination, `er_clear ()` | Source + `objdump` | **`R-02` (`SYS-02`, P2)**; **`PRE-01` (`CONC-2`/`REC-01`)**; core fold & `flush_idx++` safe | Guard `er_clear ()` in `SA_MODE`; optional `PRE-01` cleanup |
| `src/storage/page_buffer.c`: `pgbuf_flush_with_wal ()` | Storage, Concurrency, Systems | Wait/retry loop under `READ`/`WRITE` latch, caller error isolation | Source + **Level 5 `gdb` probes** | **`F-01` (`SYS-01`, P1) confirmed** | Isolate retry error stack (`er_stack_push` / `pop`) |
| `src/storage/page_buffer.c`: `pgbuf_invalidate_all ()` | Storage, Concurrency, Systems | No dirty/flushing BCB drop, bounded retry, caller error isolation | Source | **`F-01` (`SYS-01`, P1)**; `M-02` (P3), `M-03` (P3) | Isolate retry error stack; optional `M-03` wait |
| `src/storage/page_buffer.c`: `pgbuf_discard_page ()`, `pgbuf_flush_if_requested ()`, `pgbuf_flush_all_helper ()` | Recovery, Concurrency, Systems | Dirty preservation, `er_clear ()` hygiene, `ER_FAILED` return | Source | OK | None |
| `src/storage/heap_file.h`, `src/storage/heap_file.c` (`heap_flush ()`, `heap_ovf_flush ()`) | Systems, Storage | Error propagation, `pgptr` unfix ownership, `ASSERT_ERROR_AND_SET` | Source + release/debug compile | OK | None |
| `src/storage/overflow_file.h`, `src/storage/overflow_file.c` (`overflow_flush ()`) | Systems, Storage | Error propagation (`overflow_traverse` unfix leak pre-existing) | Source + release/debug compile | OK (`PRE-02` pre-existing) | Optional follow-up for `PRE-02` |
| `src/storage/tde.c` (`tde_change_mk ()`) | Systems, Storage, Recovery | Abort/skip commit on `heap_flush ()` failure, `#if !defined(CS_MODE)` | Source + release/debug compile | OK (`CBRD-29072` DWB out of scope) | None |
| `src/transaction/boot_sr.c` (`boot_dbparm_save_volume ()`) | Systems, Recovery | Error-context hygiene on ignored `heap_flush ()` | Source + release/debug compile | `M-01` (P3); crash recovery OK | Optional `er_clear ()` |

## Unchanged Consumers & Cross-Domain Boundaries

| Item | Owner | Result |
|---|---|---|
| `logpb_checkpoint ()` (`src/transaction/log_page_buffer.c`) | Recovery | Safe modulo `R-01` |
| `log_final ()` (`src/transaction/log_manager.c:2053`), `log_recovery ()` (`log_recovery.c:1007`) | Recovery | Safe (`pgbuf_flush_all` now fails on waited-for flush error) |
| `dwb_load_and_recover_pages ()` (`double_write_buffer.cpp:3350`), `log_unformat_ahead_volumes ()` (`log_recovery.c:5715`) | Recovery, Storage | Safe (aborts before data overwrite / volume unformat) |
| `file_destroy ()` / `file_rv_destroy ()` (`src/storage/file_manager.c:4256, 4265, 4409`) | Systems, Storage | Exposed to **`F-01` (`SYS-01`, P1)** Mode A & Mode B (Level 5 confirmed) |
| `disk_format ()` (`disk_manager.c:877`), `logpb_copy_volume ()` (`log_page_buffer.c:10326`) | Systems | Exposed to **`F-01` (`SYS-01`, P1)** Mode A |
| `log_sysop_end_final ()` (`log_manager.c:4166` in `SA_MODE`) | Systems | Exposed to **`R-02` (`SYS-02`, P2)** |
| `pgbuf_invalidate ()` (`page_buffer.c:3518`), `disk_set_creation ()` / `disk_set_link ()` (`disk_manager.c:1035, 1165`) | Systems, Concurrency | Pre-existing unfix-on-error leak (`PRE-03`) |
| `HA` (replication, log applier, failover) | Coordinator | **Not applicable:** no WAL record format, `LOG_RCVINDEX`, replication stream, `log_applier.c`, or wire/on-disk protocol changes. |

## Shared Challenges

| Challenge | Question | Reviewer 1 | Reviewer 2 | Coordinator Adjudication |
|---|---|---|---|---|
| **Shared Challenge #1** | Can any interleaving in `pgbuf_flush_seq_list ()` miss an unflushed `oldest_unflush_lsa <= flush_upto_lsa`, move redo past `flush_upto_lsa`, or break `page_buffer.c:5285`? | **Concurrency (`Gemini Neon (XHigh)`):** `chkpt_smallest_lsa` fold is sound modulo `CONC-1` (`R-01`), `flush_idx++` is sound, but `5285` fails due to unlocked two-read TOCTOU + missing `VPID_EQ` (`CONC-2`). | **Recovery (`Gemini Neon (High)`):** `chkpt_smallest_lsa` fold & `flush_idx++` are sound; `5285` has a pre-existing unlocked debug `assert` race (`REC-01`). | Both agree core fold is sound and `5285` has pre-existing `PRE-01`; `R-01` (`CONC-1`) retained as P2 risk. |
| **Shared Challenge #2** | In `pgbuf_flush_with_wal ()` and `pgbuf_invalidate_all ()`, can error mapping, `READ`/`WRITE` latch loops, DWB/fileio errors, or concurrent transitions drop dirty pages or misreport? | **Concurrency (`Gemini Neon (XHigh)`):** `pgbuf_invalidate_bcb` guard (`3655`) is safe, `pgbuf_flush_with_wal` loop terminates under `READ`/`WRITE` modulo `CONC-1`, retry skip gap `CONC-3` (`M-03`). | **Storage & Performance (`Gemini Neon (High)`):** `12183` (`ER_FAILED`) preserves `er_errid ()` for retry checks, retry counts are bounded (`<= 2` / `<= 2*N`), `3655` protects `DIRTY \| FLUSHING` BCBs. | Core wait/retry/guard logic sound; error-stack interaction (`SYS-01` -> `F-01`, Level 5 confirmed) requires error-frame isolation. |
