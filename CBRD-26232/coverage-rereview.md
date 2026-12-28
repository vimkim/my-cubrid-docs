# PR 8547 re-review coverage (`335ebc106e30`)

Pinned snapshot: base/merge-base `6a31cab206a2fc33b36c22c1681801bff8e3308e`, head `335ebc106e30fc12d00cfbd6be622be57824c708`.

## Changed paths and invariants

| Scope / path | Owner | Invariant checked | Evidence level & result | Remaining action |
| --- | --- | --- | --- | --- |
| `src/base/system_parameter.c`, `src/base/system_parameter.h` | Systems & Storage (`Gemini Hydrogen (High)`) + Coordinator | `PRM_ID_TEMP_WRITEBACK_SIZE` bounds (`0..INT_MAX`), `prm_size_to_io_pages` / `prm_io_pages_to_size` 64-bit arithmetic, `SysParam.java` ordinals, 4K/16K `1G` startup, `paramdump`, comments | Level 5: `r4` & `r16` server `1G` startup, `csql -S` bounds (`0`, `1`, `1G`, `INT_MAX` pages, `+1`, `-1`), `paramdump` all passed. Inherited `=MAX` abort (`I1`) separated. | None |
| `src/storage/file_io.c` (`fileio_writeback_temp_pages`, `fileio_writeback_requested_volume*`, `fileio_start_writeback`, `fileio_find_volume_info_by_id`), `src/storage/file_io.h` | Systems & Storage + Concurrency & Lifecycle (`Gemini Neon (High)`) + Coordinator | F1 atomic access (`ATOMIC_TAS_32` / `ATOMIC_INC_32` / `ATOMIC_CAS_32`), Linux `sync_file_range` error handling & comment accuracy, `INT_MAX` wrap edge case | Level 4/5: Clang 19 TSan probe passed (exit 0, 0 warnings); SA `strace` observed `sync_file_range(..., SYNC_FILE_RANGE_WRITE) = 0`; `F2` (`P3` non-blocking) `INT_MAX` wrap replayed in extracted probe. | Optional `P3` cleanup (`UINT32` counter) |
| `src/storage/file_io.c` (`fileio_Vol_info_header`, `fileio_expand_*`, `fileio_cache`, `fileio_decache`, `fileio_traverse_*`) | Concurrency & Lifecycle | Chunk allocation/publication ordering before `max_*_vols` / `next_*_volid`; fd/slot reuse safety during `fileio_decache` | Level 3: complete source proof; harmless on Linux x86-64; inherited lockless `next_temp_volid`/`vdes` reads separated as `I2`. | None |
| `src/storage/page_buffer.c` (`pgbuf_bcb_flush_with_wal`, `pgbuf_writeback_temp_page`, `pgbuf_temp_writeback_*`, `pgbuf_daemons_*`), `src/transaction/boot_sr.c` | Concurrency & Lifecycle + Systems & Storage | `is_temp` & DWB bypass gating, daemon wakeup/100ms looper liveness, `CBRD-28307` CDC shutdown ordering, exhaustive daemon/pool teardown audit | Level 3: `boot_sr.c:3116,3480` destroys CDC before `pgbuf_daemons_destroy`; no live thread can call `pgbuf_bcb_flush_with_wal` concurrently; `pgbuf_Temp_writeback_daemon` destroyed last (`NULL` fallback to sync). | None |
| Recovery & HA | Concurrency & Lifecycle | No WAL, log format, page format, undo/redo, vacuum, or HA stream/protocol changes | Level 2–3: N/A (source-verified across all 5 files and callers). | None |

## Shared challenge question

- **Question:** Is `vol_info_p->temp_written_pages` (`ATOMIC_INC_32` + `count < threshold` + `ATOMIC_CAS_32(..., count, 0)`) safe at `threshold` up to `INT_MAX` under concurrent writers?
- **Systems & Storage (`Gemini Hydrogen (High)`):** No — signed `int` overflows to `INT_MIN` with 2 concurrent writers at `INT_MAX - 1`, failing CAS and wedging the counter negative (`P3`).
- **Concurrency & Lifecycle (`Gemini Neon (High)`):** No — independently reached the identical 2-thread interleaving (`INT_MAX -> INT_MIN`), noting even subsequent dynamic lowering of `temp_writeback_size` keeps writeback off until `2^31` more pages are written (`P3`).
- **Coordinator replay:** Reproduced verbatim on extracted production code (`c1_probe`: `70` wraps in 2,000 2-thread trials). Adjudicated `F2` (`P3`, non-blocking).

## Checks executed

| Check | Revision / Build | Command | Outcome | Artifact |
| --- | --- | --- | --- | --- |
| Build & install | `335ebc106e30` (`debug_gcc`) | `just configure-build-and-install` | Passed (exit 0) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/build.log` |
| Static diff check | `6a31cab206a2..335ebc106e30` | `cubrid-static-check 6a31cab206a2... 335ebc106e30...` | Passed (0 cppcheck/CPD/CCN; 1 `REGISTER_DAEMON` tidy note; exit 1 due to tidy info) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/static-check.md` |
| F1 TSan probe | `335ebc106e30` extracted | `clang++-19 -fsanitize=thread ... && ./request_probe_tsan [race]` | Passed (exit 0, 0 TSan warnings) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/tsan-probe.txt` |
| 4K/16K `1G` & bounds | `335ebc106e30` (`debug_gcc`) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/probe/probe_b.sh` | Passed (`1G` server start/stop, bounds, `paramdump`; `=MAX` exit 134 matches `max_flush_size_per_second=MAX` baseline) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/probe-b.txt` |
| SA `sync_file_range` | `335ebc106e30` (`debug_gcc`) | `strace -f -yy -e trace=sync_file_range ... csql -S -u dba r16` | Passed (`sync_file_range(..., SYNC_FILE_RANGE_WRITE) = 0`, exit 0) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/strace-sfr.txt` |
| C1 `INT_MAX` probe | `335ebc106e30` extracted | `clang++-19 -std=c++17 -O2 -pthread ... && ./c1_probe` | Reproduced `F2` (`70/2000` wraps to `INT_MIN`) | `/tmp/cubrid-pr-8547-rereview-335ebc106e30/evidence/c1-probe.txt` |

## Limits

- Benchmarks on `2M` rows, `flush-latency.sh`, slow/stable-write block devices, and multi-temp-volume contention were not re-run in this re-review (prior performance measurements and `shell_perf/_40_guava/cbrd_26232` results are recorded in the PR description and `tc-4921-rereview-2.md`).
- Full-server ThreadSanitizer runtime was not built (`request_probe_tsan` exercises the verbatim extracted request structs/functions).
- `ctest` was not run (`UNIT_TESTS:BOOL=OFF` in preset; prior review noted 0 registered tests in default build).
