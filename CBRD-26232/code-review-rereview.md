# PR 8547 temporary-page writeback re-review

Review date: 2026-12-28, Asia/Seoul. This report re-evaluates [CUBRID/cubrid#8547](https://github.com/CUBRID/cubrid/pull/8547) (`CBRD-26232`) at its updated head after the [2026-11-17 review](code-review.md) (`02bebe817909`), the 2026-11-19 fix and approval (`b68bcdac32`), the merge of `CBRD-28307` onto `develop`, and the `335ebc106e30` parameter upper-limit and comment update.

**Verdict: no-confirmed-findings (zero blocking P0/P1/P2 defects; 1 non-blocking P3 edge case). Follow-up review required: no (`APPROVE`).** The earlier P2 request-flag race (`F1`) remains fixed and passes Clang ThreadSanitizer at `335ebc106e30`. The prior CDC shutdown overlap risk (`CBRD-28307`) is resolved on the merge base, volume-cache expansion and dismount concurrency are accounted for, `temp_writeback_size=1G` starts and runs on both 4 KiB and 16 KiB databases, and standalone `sync_file_range` writeback is verified. One low-impact signed 32-bit `int` wrap edge case (`F2`, P3) exists when `temp_writeback_size` is configured at or near `INT_MAX` pages under concurrent writers, and two pre-existing inherited behaviors (`I1` `=MAX` assertion in `sysprm_get_param_range`, `I2` lockless `fileio_Vol_info_header` reads) are documented separately without blocking merge.

## Reviewed snapshot

| Identity | Value |
| --- | --- |
| PR base / merge base (`develop`) | `6a31cab206a2fc33b36c22c1681801bff8e3308e` |
| PR head | `335ebc106e30fc12d00cfbd6be622be57824c708` |
| Patch SHA-256 | `3891899c2f82d1e1c77572d32943fbc212188bc9652a21622a66300ac8bf8fa5` |
| Comparison | `git diff 6a31cab206a2fc33b36c22c1681801bff8e3308e 335ebc106e30fc12d00cfbd6be622be57824c708` |
| Diff size | 5 files (`+277 / -3`); zero submodule pointer changes |

All five changed paths were inspected in the clean worktree at `335ebc106e30fc12d00cfbd6be622be57824c708` without modifying submitted source: [`src/base/system_parameter.c`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/base/system_parameter.c), [`src/base/system_parameter.h`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/base/system_parameter.h), [`src/storage/file_io.c`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.c), [`src/storage/file_io.h`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.h), and [`src/storage/page_buffer.c`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/page_buffer.c). [Coverage](coverage-rereview.md) records full path ownership, shared challenge results, N/A domain proofs, and limits.

## Resolution of prior review and handoff items

| Prior item (`02bebe817909`) | Current status (`335ebc106e30`) | Evidence |
| --- | --- | --- |
| **F1 (P2)**: `temp_writeback_requested` plain read vs `ATOMIC_TAS_32` race | **Resolved** (Level 4) | Both [`fileio_writeback_temp_pages`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.c#L562) and [`fileio_writeback_requested_volume`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.c#L582) use `ATOMIC_TAS_32` exclusively. Re-running the extracted probe with Clang 19 `-fsanitize=thread` over 100,000 concurrent iterations exited 0 with 0 TSan warnings. |
| **Handoff #2**: CDC daemon shutdown overlap with `pgbuf_daemons_destroy` | **Resolved on merge base** (Level 3) | Commit `8819caa7e56e` (`CBRD-28307`) is merged into `6a31cab206a2`. Both [`boot_restart_server`](https://github.com/CUBRID/cubrid/blob/6a31cab206a2fc33b36c22c1681801bff8e3308e/src/transaction/boot_sr.c#L3116-L3124) and [`xboot_shutdown_server`](https://github.com/CUBRID/cubrid/blob/6a31cab206a2fc33b36c22c1681801bff8e3308e/src/transaction/boot_sr.c#L3480-L3483) now stop `cdc_daemons_destroy ()` before `pgbuf_daemons_destroy ()`. Exhaustive audit of all remaining daemons/worker pools confirmed none reach `pgbuf_bcb_flush_with_wal`. |
| **Handoff #3**: Volume-info cache growth and slot/fd reuse vs scanner | **Cleared** on x86-64 (Level 3) | `fileio_expand_permanent_volume_info` / `fileio_expand_temporary_volume_info` initialize `volinfo[idx]` under `header_p->mutex` before advancing `max_*_vols` and `next_*_volid`; chunks are freed only in `fileio_dismount_all` after `pgbuf-temp-writeback` is joined. `SYNC_FILE_RANGE_WRITE` on a closed or reused fd returns ignored `EBADF`/`ESPIPE` or issues a harmless writeback hint. Inherited lockless reads of `next_temp_volid`/`vdes` are separated as `I2`. |
| **Handoff #6**: Private TC PR `#4921` (`paramdump` & `shell_perf` TC) | **Approved separately** | Reviewed and `APPROVE`d at `985eb3859c7a` on 2026-12-11 ([`tc-4921-rereview-2.md`](tc-4921-rereview-2.md)). |

## Non-blocking minor finding (P3)

### F2 (P3, non-blocking): Signed 32-bit `int` overflow in `fileio_writeback_temp_pages` at `threshold` near `INT_MAX`

- **Location**: [`src/storage/file_io.c:241`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.c#L241), [`src/storage/file_io.c:546-557`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/storage/file_io.c#L546-L557), [`src/base/system_parameter.c:6061`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/base/system_parameter.c#L6061).
- **Preconditions & mechanism**: Commit `335ebc106e30` raised `PRM_ID_TEMP_WRITEBACK_SIZE` `upper_limit` to `INT_MAX` pages (`2,147,483,647`), matching `max_flush_size_per_second` and `pb_sync_on_flush_size`. However, `vol_info_p->temp_written_pages` and local `count` are signed 32-bit `int`. When `threshold = INT_MAX` (~8 TiB at 4 KiB pages, ~32 TiB at 16 KiB pages) and `temp_written_pages` reaches `INT_MAX - 1`, two concurrent flush threads (`T1`, `T2`) can interleave:
  1. `T1`: `ATOMIC_INC_32 (&vol_info_p->temp_written_pages, 1)` returns `2147483647` (`INT_MAX`).
  2. `T2` (before `T1`'s CAS): `ATOMIC_INC_32` increments `INT_MAX + 1`, wrapping to `INT_MIN` (`-2147483648`, signed overflow UB; `count < threshold` evaluates true, so `T2` returns `false` without CAS).
  3. `T1`: `ATOMIC_CAS_32 (&vol_info_p->temp_written_pages, INT_MAX, 0)` fails because memory holds `INT_MIN`.
- **Coordinator replay (Level 4, extracted production code)**: Compiled `fileio_writeback_temp_pages` + `porting.h` atomics with `clang++-19 -std=c++17 -O2 -pthread` (`threshold = INT_MAX`, `temp_written_pages = INT_MAX - 1`). Both deterministic interleaving and 2-thread race trials reproduced the wrap (`70` wraps in 2,000 trials; first at trial 5: `temp_written_pages=-2147483648 r1=0 r2=0 requested=0`).
- **Impact & why non-blocking (`P3`)**: No crash, memory corruption, or durability/data loss occurs. Practical reachability is negligible because configuring an 8–32 TiB writeback threshold (when `0` disables writeback) and writing `2^31` temporary pages to one volume is unrealistic, and the worst effect is suppressing the advisory writeback hint on that volume for `2^31 + threshold` writes. If cleaned up in a follow-up or minor pass, changing `temp_written_pages` and `count` to `UINT32` (comparing `(UINT32) count < (UINT32) threshold`) eliminates the wrap at `INT_MAX`.

## Parameter upper-limit (`INT_MAX`) and comment verification

1. **4 KiB & 16 KiB server startup with `temp_writeback_size=1G` (Level 5)**:
   - Tested on a fresh `debug_gcc` build/install in isolated scratch databases `r4` (`4096`-byte pages) and `r16` (`16384`-byte pages) with `stored_procedure=no`.
   - Both `r4` and `r16` started in server mode (`cubrid server start`), executed `SELECT 1` and `;get temp_writeback_size` (`1.0G`), dumped `[S*] temp_writeback_size=1.0G (1.0M)` / `(4.0M)` via `cubrid paramdump -C`, and stopped cleanly.
2. **SA boundary & formatting checks (`csql -S`, `cubrid paramdump -S`) (Level 5)**:
   - `r4` (`4 KiB`): `0 -> 0.0B`, `1 -> 4.0K`, `1G -> 1.0G`, `8796093018112` (`INT_MAX * 4096`) `-> 8.0T`; `8796093022208` (`INT_MAX + 1` pages) and `-1` rejected while preserving `1.0G`.
   - `r16` (`16 KiB`): `0 -> 0.0B`, `1 -> 16.0K`, `1G -> 1.0G`, `35184372072448` (`INT_MAX * 16384`) `-> 32.0T`; `35184372088832` (`INT_MAX + 1` pages) and `-1` rejected while preserving `1.0G`.
   - `cubrid paramdump -S r16` with `temp_writeback_size=35184372072448` printed `[S*] temp_writeback_size=32.0T (4.0M)`. `prm_io_pages_to_size` widens `page_value` to `UINT64` before multiplying by `IO_PAGESIZE`, so no 32-bit multiplication overflow occurs.
3. **Comment accuracy (Level 2)**:
   - Verified `src/base/system_parameter.c:6051-6053` and `src/storage/file_io.c:518-521` accurately match live code: DWB skips `is_temp` pages (`page_buffer.c:12035, 12095`), `fileio_synchronize_all` walks permanent volumes only (`file_io.c:4845`), and `fileio_synchronize_volume` skips permanent volumes with temporary purpose (`file_io.c:4804-4807`).
4. **Standalone `sync_file_range` hook execution at `335ebc106e30` (Level 5)**:
   - Ran `csql -S -u dba r16` with `;set temp_writeback_size=64K`, inserting 50,000 rows and building an index under `strace -f -yy -e trace=sync_file_range`: observed `sync_file_range(116<.../r16_t32766>, 0, 0, SYNC_FILE_RANGE_WRITE) = 0` and exit 0.

## Pre-existing inherited behaviors (not introduced by PR #8547)

- **I1 — `=MAX` / `=MIN` keyword abort on `PRM_INTEGER | PRM_SIZE_UNIT | PRM_DIFFER_UNIT` parameters**: Calling `csql -S` with `;set temp_writeback_size=MAX` aborts at `src/base/system_parameter.c:7723` (`prm_io_pages_to_size`: `Assertion 'false' failed`, exit 134) because [`sysprm_get_param_range`](https://github.com/CUBRID/cubrid/blob/335ebc106e30fc12d00cfbd6be622be57824c708/src/base/system_parameter.c#L9312-L9325) invokes `PRM_ADJUST_FOR_GET_INTEGER_TO_INTEGER` (`out_type == PRM_INTEGER`) whenever `PRM_DIFFERENT_UNIT` is set. Control test on pre-existing `;set max_flush_size_per_second=MAX` reproduced the identical abort (exit 134). This is a pre-existing `system_parameter.c` defect across all size-unit integer parameters, not caused by PR #8547.
- **I2 — Lock-free reads of `next_temp_volid` / `vdes` in `fileio_Vol_info_header`**: `fileio_traverse_temporary_volume` (`file_io.c:3400`) and `fileio_writeback_requested_volume` (`file_io.c:588`) read `next_temp_volid` and `vdes` as plain `int`s without `fileio_Vol_info_header.mutex`, matching `fileio_get_volume_descriptor` and `fileio_synchronize_all`. Because `pgbuf-temp-writeback` runs periodically concurrently with `fileio_cache` / `fileio_decache` (including `boot_remove_all_temp_volumes`), a full-server TSan run or weakly-ordered non-x86 architecture could observe a race on `next_temp_volid`/`vdes`; on Linux x86-64 it causes no crash, UAF, or corruption.
- **I3 — `[@DB]` reload behavior on 4 KiB DBs**: Documented in the [2026-11-17 report](code-review.md) (`system_parameter.c:6581`); unchanged and outside PR #8547 scope.

## Build and static checks

- **`just configure-build-and-install` (`debug_gcc`)**: Passed (exit 0); built server, standalone, and client targets and installed to isolated `$HOME/.cub/install/CBRD-26232/debug_gcc`.
- **`git diff --check 6a31cab206a2fc33b36c22c1681801bff8e3308e 335ebc106e30fc12d00cfbd6be622be57824c708`**: Passed (exit 0).
- **`cubrid-static-check 6a31cab206a2 335ebc106e30`**: Analyzed all 5 changed files with `compile_commands.json` (no skipped files). `cppcheck`: 0 new; `PMD CPD` duplicate code: 0 new; `lizard` complexity: 0 flagged (`fileio_writeback_temp_pages` CCN 8, length 41); `clang-tidy`: 1 pre-existing macro-pattern warning (`page_buffer.c:19100` `bugprone-throwing-static-initialization` on `REGISTER_DAEMON (pgbuf_temp_writeback)`), matching sibling daemons.

## Budget and completion

Bounded review using 2 specialist subagents (`Gemini Hydrogen (High)` for Systems & Storage; `Gemini Neon (High)` for Concurrency, Lifecycle, Recovery/HA N/A verification), each scoped to a 15-minute target without nested subagents, plus coordinator reservation (~25 min) for build, static check, TSan replay, `INT_MAX` probe, and 4K/16K runtime boundary probes. No hard token/cost cap was enforced by the harness, and per-agent token telemetry is unavailable. All planned coverage items completed at Level 2–5, zero blocking defects remain, and no follow-up code review is required (`APPROVE`).
