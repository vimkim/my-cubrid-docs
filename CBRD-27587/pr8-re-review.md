# CUBRID/cubrid-contrib PR #8 Re-Review — `cub_ctv` (`eda922b9e30c`, CBRD-27587)

- **PR:** https://github.com/CUBRID/cubrid-contrib/pull/8 — `[CBRD-27587] cub_ctv 크리티컬 섹션 뷰어 유틸리티`
- **Issue:** [CBRD-27587](https://jira.cubrid.org/browse/CBRD-27587)
- **Reviewed snapshot:** base `79af716ed407c5f6aa6b4d82cf10f364964f0cef` (`main`) / head `eda922b9e30c3c9eaa6fd067d87086b081e6282e` (merge base equals base; PR total +19,648/-0 across 61 files).
- **Prior review:** [pr8-code-review.md](pr8-code-review.md) at head `1d808407ab759989e2dc155754b0266107aa7392` (plus narrow check of `b0fd5532fede909bc5b97c278bf5f778a791c2cb`).
- **Delta inspected:** `1d808407ab759989e2dc155754b0266107aa7392..eda922b9e30c3c9eaa6fd067d87086b081e6282e` (26 commits after `1d80840`; 25 after `b0fd553`).
- **Review date:** 2026-12-29 (Asia/Seoul)
- **Method:** `cubrid-code-review` workflow with 4 specialist reviewers covering disjoint slices plus Shared Challenge Q1, clean-copy builds (`gcc` static/dynamic, `clang -Wall -Wextra -Wshadow`, `clang` ASan+UBSan), offline regression suites (`LANG=C` and `LANG=ko_KR.UTF-8`), and coordinator real-code replay of every confirmed candidate.

## Verdict

**`changes-required` (`REQUEST_CHANGES`).** Confirmed findings: **9 total** (`P0: 0, P1: 0, P2: 3, P3: 6`; `blocking_count: 3`).

All 4 prior P2 findings (`REC-2`, `LIVE-1`, `LIVE-3`, and `THR-1` for old ABI and >15-byte SSO strings) and all prior P3 fixes checked (`TGT-1/2/3`, `DSP-1/2/3/4/6`, `MSG-1`, `TXT-1`, `REC-3/6/R1`) were addressed cleanly. The major new commits — `55fa1d1` (batched `process_vm_readv` identity prefetch), `9718b39` (overflow guards, 256 MiB thread cap, `--dump` pool reread), `48697b8` (musl static default and `clock_iso` fix), `e6b968e` (48-function CCN refactoring across 17 `.c` files), `1cc4200` (mawk/gawk portability), and `928a811`/`5c68eb3`/`eda922b` (PR cleanup and documentation sync) — passed audit with zero behavioral regressions found.

Three P2 defects remain, each reproduced against the pinned `eda922b` source:

| ID | Priority | Summary |
|---|---|---|
| [POOL-1](#pool-1-p2--pool_walk-can-emit-a-group-count-above-pool_max_entries-65536-making---replay-reject-the-tools-own-recording) | P2 (blocking) | `pool_walk` can emit a group count `> POOL_MAX_ENTRIES` (`65536`), causing `rd_G` in `--replay` to reject `cub_ctv`'s own recording |
| [THR-1B](#thr-1b-p2--user_moved-checks-c11-sso-length--15-instead-of-pointer-missing-in-place-user-switches-on-heap-shrunk-strings) | P2 (blocking) | `user_moved` checks C++11 SSO length `<= 15` instead of the SSO local-buffer pointer, missing in-place DB user switches on heap-shrunk strings for up to 3 windows |
| [THR-2B](#thr-2b-p2--view_add_chain-walks-thr_waiters_mem2-without-cs_queues_now-verification) | P2 (blocking) | `view_add_chain` walks `thr_waiters_mem2` without re-checking `cs_queues_now`, leaving snapshot and re-walked live frames exposed to the stale-head wait-chain race |
| [P3 findings](#p3-findings-non-blocking) | P3 ×6 | `REC-REAL`, `THR-1C`, `THR-4B`, `THR-1-SAME`, `REC-Q`, `BUILD-ARGS` |

**Follow-up review required: `yes`.** Re-verify the fixes for `POOL-1`, `THR-1B`, and `THR-2B` (plus callers) once updated. The P3 items are non-blocking.

No hard budget cap was enforced. Details are under [Budget](#budget).

---

## Verification of Prior Fixes and Delta Commits

| Item / Commit | Status | Verification Evidence |
|---|---|---|
| `REC-2` (`43c2e1a`) | Verified | `act_add` ([`ctv_sampler.c:304-352`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_sampler.c#L304-L352)) stamps `w->act_last[k] = w->st.samples` so multiple queued threads of the same `tran` are counted once per sample (checked sample 0, multi-CS, `REC_SAMPLES_MAX`). |
| `LIVE-1` (`4dce235`) | Verified | `verdict_action` ([`ctv_screen.c:372-378`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_screen.c#L372-L378)) checks `top->carried` first and suppresses holder blame while keeping `who` factual. Verified by `t13_verdict.sh`. |
| `LIVE-3` (`79670aa`) | Verified | `holder_is_worker` ([`ctv_verdict.c:374-377`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_verdict.c#L374-L377)) excludes `"transaction"` request workers and unnamed threads from daemon blame and capacity rows across `ctv_screen.c`. |
| `THR-1` (`153d6b2`, `f76bb47`) | Partial | Fixed for COW builds and SSO strings `> 15` bytes (`J` records and summary screen `user was <prev>`). Remaining heap-shrunk SSO gap tracked as `THR-1B` (P2); secondary view gaps tracked as `THR-1C` and `THR-1-SAME` (P3). |
| `THR-2` (`f554ead`) | Partial | Fixed in `live_walk_queue` (`ctv_sampler.c:457-472`) using `cs_queues_now`; `view_add_chain` call site remains unguarded (`THR-2B`, P2). |
| `THR-4` (`f09be06`) | Partial | Fixed in `live_owner_slot` when `owner != w->own_last[i]` (`ctv_sampler.c:401-405`). Remaining capture/JSON gap tracked as `THR-4B` (P3). |
| `TGT-1/2/3` (`ab80e71`, `eff0bb0`) | Verified | `proc_state_start` ([`ctv_proc.c:73-96`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_proc.c#L73-L96)) handles `comm` with spaces/parens and takes 18 steps to field 22 (`starttime`); `resolve_target` filters unreadable servers; `ctv_elf.c` checks 8-byte alignment and bounds. |
| `DSP-1/2/3/4/6`, `MSG-1`, `TXT-1`, `REC-3/6/R1` | Verified | `t5_replay.sh` and `t39_text_paths.sh` pass under `LANG=C` and `LANG=ko_KR.UTF-8` and ASan+UBSan; `kok_IN` locale rejected; bidi controls sanitized; `buf_cat`, `on_tstp` orphaned-pgrp recovery, `t39` atomics (`9a9e18e`), and `run_finish` `fclose` error reporting verified. |
| `48697b8` (musl static & `clock_iso`) | Clean | `build.sh` prefers `musl-gcc -static`, falls back cleanly to glibc static/dynamic; `clock_iso` formats year directly via `snprintf` (avoiding musl `+10000` at `REC_TS_MAX`); `NOTICE`/`docs/build.md` accurate. |
| `55fa1d1` (batched `process_vm_readv`) | Clean | `mem_gather_ok` / `gather_readv` (`ctv_mem.c:88-186`) respects `IOV_MAX` (1024), handles short reads and `EPERM`/`ENOSYS` fallback via `pread_one`, bounds `PF_LEN`, and cleans up on OOM. |
| `9718b39` (overflow & `stats_untear`) | Clean | 64-bit reader sum with `THR_MAX` check (`ctv_frame.c:485-491`), `THR_IMAGE_MAX = 256 MiB` cap (`ctv_thr.c:717-721`), `INT_MAX` clamp in `os_count`, and shared `stats_untear` in `--dump` pool walk (`ctv_pool.c:132`). |
| `e6b968e` (CCN refactor of 48 functions) | Clean | Full line-by-line diff audit across all 17 refactored `.c` files (`ctv_screen.c`, `ctv_term.c`, `ctv_tran.c`, `ctv_thr.c`, `ctv_thr_probe.c`, `ctv_sampler.c`, `ctv_live.c`, `ctv_verdict.c`, `ctv_frame.c`, `ctv_rows.c`, `ctv_rec.c`, `ctv_replay.c`, `ctv_pool.c`, `ctv_json.c`, `ctv_elf.c`, `ctv_mem.c`, `cub_ctv.c`) found zero behavioral regressions. |
| `1ee9a91` (strict record numeric checks & `cpu -`) | Partial | Integer range checks and `cpu -` handling are sound; uncovered mismatch with `pool_walk` (`POOL-1`, P2) and remaining `strtod(..., NULL)` / `rd_Q` gaps (`REC-REAL`, `REC-Q`, P3). |
| `928a811`, `1cc4200`, `5c68eb3`, `eda922b` | Clean | Zero dead references after PR file cleanup; mawk/gawk portability fixes verified; docs (`architecture.md`, `limitations.md`, `usage.md`, `critical-sections.md`) match source. |

---

## Confirmed Findings

### POOL-1 (P2) — `pool_walk` can emit a group count above `POOL_MAX_ENTRIES` (`65536`), making `--replay` reject the tool's own recording

**Where**
- [`ctv_pool.c:221, 243-246`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_pool.c#L221-L246) (`pool_walk`)
- [`ctv_rec.c:1199`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_rec.c#L1199) (`rd_G`)

**How it happens**
- `1ee9a91` bounded `rd_G` with `rec_num (tok[2], 0, POOL_MAX_ENTRIES)` (`65536`), assuming the writer never emits `g[k].cnt > 65536`.
- However, `pool_walk` checks `pw.total >= POOL_MAX_ENTRIES` only at the top of the per-chunk `while` loop (`ctv_pool.c:221`) and then loops unconditionally over all `nent` (`64..512`) entries of that chunk (`ctv_pool.c:243-246`).
- If `pw.total < 65536` upon entering a chunk (for example, `65535` after an earlier `NONE` slot), processing the entire chunk pushes `pw.total` (and `g[k].cnt` if entries share `(type, name)`) up to `65535 + 512 = 66047`. `rec_frame_tail` writes `G <type> <cnt> ...`, and `--replay` aborts at that `G` line with `malformed record file`.

**Reproduction (coordinator replay, Level 4)**
- Built a self-target program linking `ctv_pool.c`, `ctv_rec.c`, etc. against pinned `eda922b`, containing 257 `sync_Stats` chunks (`nent = 256`: chunk 0 has 1 `NONE` + 255 active `MUTEX "M"` entries; chunks 1..256 have 256 active `MUTEX "M"` entries each = 65,791 active entries), captured with `view_capture_pool` + `view_record_frame`, then ran `cub_ctv --replay ... --detail`:
  ```text
  pool_state=1 npool=1 g[0].cnt=65791 (POOL_MAX_ENTRIES=65536) truncated=-1
  G 4 65791 65791 0 M
  p2 replay exit=1 stderr=cub_ctv: malformed record file at p2_pool.rec:7
  ```

**Impact.** Any pool snapshot whose active count crosses `65536` mid-chunk produces a `.rec` file that `cub_ctv --replay` refuses to read.

**Fix direction.** Check `pw.total >= POOL_MAX_ENTRIES` inside the per-entry loop in `pool_walk` (setting `*truncated = hop` and breaking out of both loops), so `pw.total` and every `g[k].cnt` strictly satisfy `<= POOL_MAX_ENTRIES`.

---

### THR-1B (P2) — `user_moved` checks C++11 SSO length (`<= 15`) instead of pointer, missing in-place user switches on heap-shrunk strings

**Where**
- [`ctv_tran.c:1018`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_tran.c#L1018) (`user_moved`)
- Contrast [`ctv_tran.c:282`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_tran.c#L282) (`read_sso_string`) and [`ctv_tran.c:1115-1116`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_tran.c#L1115-L1116) (`pf_range`).

**How it happens**
- Both `threads` and `live` reviewers independently identified this bug in Shared Challenge Q1.
- In CUBRID (`src/transaction/client_credentials.hpp` / `.cpp`, `clientids::set_user`), `db_user` is a `std::string` mutated via `string_ncopy` (`db_user.assign(...)`, never `shrink_to_fit()`). Under libstdc++ C++11 SSO ABI (`SSO_STRIDE == 32`), once a persistent CAS slot serves any `> 15`-byte username, `db_user._M_p` points to a heap buffer and remains on the heap even after later logins assign `<= 15`-byte usernames (`"ALICE"` -> `"HENRY"`).
- `pf_range` (`ctv_tran.c:1115`) checks `p != addr + SSO_LOCAL_OFF` and actually prefetches `"HENRY"` via `process_vm_readv`. However, `user_moved` (`ctv_tran.c:1018`) checks `rd_u64(img, (size_t) SSO_STRIDE + 8) <= SSO_LOCAL_MAX` (`size <= 15`). Because `size == 5 <= 15`, `_M_p`, `size`, `cap`, and `trid` all match the cached `IDENT_CACHE` key, `user_moved` returns `0` without calling `read_std_string`, and `ident_cache_hit` serves stale `"ALICE"` for up to `IDENT_CACHE_TTL` (3) windows until the cache expires—misattributing `"HENRY"`'s activity to `"ALICE"` and emitting `J` / `user was ALICE` up to 3 windows late.

**Reproduction (coordinator replay, Level 4)**
- Self-target probe (`ctv_tran.c` with SSO layout `db_user` in heap buffer `cap = 31`, `len = 5`, `"ALICE"` overwritten in place to `"HENRY"`):
  ```text
  win1 (mem=ALICE): got user=ALICE
  win2 (mem=HENRY): got user=ALICE
  win3 (mem=HENRY): got user=ALICE
  win4 (mem=HENRY): got user=ALICE
  win5 (mem=HENRY): got user=HENRY
  ```

**Impact.** On C++11 ABI CUBRID servers with a persistent CAS that once used a `> 15`-character DB username, later short-username switches on that CAS are misattributed to the previous user for up to 3 live windows (both live display and recorded frames).

**Fix direction.** Replace `rd_u64 (img, (size_t) SSO_STRIDE + 8) <= SSO_LOCAL_MAX` in `user_moved` with the same inline-buffer pointer test used by `read_sso_string` and `pf_range`:
`rd_u64 (img, (size_t) SSO_STRIDE) == tdes + (uint64_t) span_lo + (uint64_t) SSO_STRIDE + SSO_LOCAL_OFF`.

---

### THR-2B (P2) — `view_add_chain` walks `thr_waiters_mem2` without `cs_queues_now` verification

**Where**
- [`ctv_frame.c:201`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L201) (`view_add_chain`), called from `capture_slots` ([`ctv_frame.c:455`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L455)) after `view_capture_idents` ([`ctv_frame.c:511`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L511)).

**How it happens**
- `f554ead` added `cs_queues_now()` verification after `thr_waiters_mem2()` inside `live_walk_queue` (`ctv_sampler.c:461-470`), fixing the stale-head wait-chain race for sampler `ACT_WAIT` accumulation.
- However, `view_add_chain` (`ctv_frame.c:195-206`) is a second `thr_waiters_mem2()` caller whose `else` branch runs in:
  1. every snapshot capture (`w == NULL`),
  2. any live window where `live_walk_queue` discarded a stale chain (`w->wq_last[cs] = 0`) or the queue head changed near window end, and
  3. ~80% of windows during a sustained stall (when `mono_s() - w->ch_walked[cs] >= OS_SAMPLE_MIN_S` (`50ms`), because `CHAIN_REWALK_S` is `250ms`), and it runs *after* `view_capture_idents()` (1–3 ms for 1,000 sessions).
- Because `view_add_chain` never calls `cs_queues_now()`, a head served from CS X and re-queued on CS Y before/during the walk still records CS Y's waiters under CS X's `Q` line / `{wq: ...}` chain and `view.slot_tran[]`.

**Reproduction (coordinator replay, Level 4)**
- Linked `ctv_frame.c` with `--wrap=cs_queues_now` (returning moved `HEAD_B`) and `--wrap=thr_waiters_mem2` (returning slots `[10, 30]` where `30` is CS 1's waiter) and called `view_capture(&lo, rows, ...)`:
  ```text
  snapshot: nw=2 slots=[10,30] cs_queues_now_calls=0
  live(wq_last=0): nw=2 slots=[10,30] cs_queues_now_calls=0
  ```

**Impact.** Snapshot mode and most live frame captures remain exposed to the `THR-2` cross-CS wait-chain contamination that `f554ead` intended to eliminate.

**Fix direction.** Pass `w->cs_base` (and `cs_base` in snapshot mode) to `view_capture` / `view_add_chain`, call `cs_queues_now` after `thr_waiters_mem2`, and set `c->n = 0` (before `view_add_slot_tran`) when either head changed.

---

## P3 Findings (non-blocking)

All 6 P3 items below were reproduced by the coordinator at `eda922b9e30c`:

| ID | Location | Summary & Coordinator Replay |
|---|---|---|
| `REC-REAL` | [`ctv_rec.c:539-548`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_rec.c#L539-L548) (`rec_real`) | Calls `strtod(tok, NULL)` without checking `endptr`. Mutating `C 1` `total_ms="garbage"` and `max_ms="1.5xyz"` in `demodb-live.rec` exits `0` and emits `'total_ms': 0.0, 'max_ms': 1.5` in `--json`. |
| `THR-1C` | [`ctv_rows.c:671-672`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_rows.c#L671-L672), [`ctv_frame.c:204, 648`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L204) | `live_print_row` (`held == 1`) and `view_add_chain` (`else` branch) pass `cpid = -1`, so `view_identity_seen` returns `0` instead of `3` and drops `user was <prev>` in scrolling live/replay, `--detail`, and re-walked `{wq:}`. Replay with `J` present on `tran 1`: `rwlock=-1` omits `user was ALICE`, whereas `rwlock=0` prints `user was ALICE`. |
| `THR-4B` | [`ctv_frame.c:47`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L47), [`ctv_json.c:87`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_json.c#L87), [`ctv_sampler.c:394`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_sampler.c#L394) | `view_add_tid` and `ctv_json.c` omit `thr_slot_is()`, and `live_owner_slot` skips it when a recycled `pthread_t` matches `w->own_last[i]`. Self-target probe: `thr_index_of_tid_mem(reused_owner)=0, thr_slot_is=0`, yet `view_slot_of_tid(reused_owner)=0` (expected `-1`). |
| `THR-1-SAME` | [`ctv_frame.c:241-277`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_frame.c#L241-L277), [`ctv_rows.c:138, 270`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_rows.c#L138), [`ctv_screen.c:789`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_screen.c#L789) | `ident_same` compares all 6 `TRAN_IDENT` strings, so changing `info`/`ip`/`program` for the same `(tran, cpid)` emits `J` with the same `user`, and renderers print `[DBA@... user was DBA]`. |
| `REC-Q` | [`ctv_rec.c:931-950`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_rec.c#L931-L950) (`rd_Q`) | Bounds `cn` against `REC_TOKENS_MAX` (`68`) instead of `THR_WAITERS_MAX` (`64`), skipping `hex(tok[1])` and `rec_slot` checks when `cn > 64` or tables are full. Replaying `Q NOTHEX 65` + 65 `badtok` tokens in `demodb-snapshot.rec` exits `0`. |
| `BUILD-ARGS` | [`cub_ctv/build.sh:15-18`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/build.sh#L15-L18) | Validates only `${1:-}` and ignores extra arguments (`./build.sh --list-sources bogus_extra_arg` exits `0`). |

---

## Unverified Risks and Dropped Candidates

- **Source-only minor notes (unreproduced):**
  - [`ctv_proc.c:79-90`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_proc.c#L79-L90) (`proc_state_start`): does not verify `p[3] == ' '` before `p += 3; strchr(p + 1, ' ')` on a synthetic `/proc/<pid>/stat` truncated immediately after the state byte.
  - [`ctv_verdict.c:366`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_verdict.c#L366) (`daemon_name`): calls `view_os_of(hold_thr0[i])` rather than `view_os_at(hold_thr0[i], i)` first; only matters if a thread slot died and was reused across two CSes in one window.
  - [`ctv_thr.c:931`](https://github.com/CUBRID/cubrid-contrib/blob/eda922b9e30c3c9eaa6fd067d87086b081e6282e/cub_ctv/src/ctv_thr.c#L931) (`thr_cache_refresh`): `(time_t) mono_s()` truncates fractional seconds passed to `every(&thr_ids_at, ..., 1.0)`, widening the initial refresh gap up to ~1.99 s.
  - `docs/usage.md:124,394`: sample terminal output explicitly notes pre-update `디스크/CPU` wording pending fixture re-recording.
- **Dropped candidate:** Narrow+tall terminal scroll (`45x40`, `45x45`, `35x45` PTY checks with `demodb-live.rec`) — disproven by coordinator PTY replay (`physical_rows == 40 <= 40` on `45x40`, `45 <= 45` on `45x45` and `35x45`, zero scrolling).

---

## Verification and Limits

- **Clean-copy builds (`gcc` 11.5.0 static glibc, `gcc` dynamic, `clang` 23.1.5 `-Wall -Wextra -Wshadow`):** all passed with 0 warnings.
- **Offline suites (`t5_replay.sh`, `t13_verdict.sh`, `t39_text_paths.sh`):** all passed under `LANG=C`, `LANG=ko_KR.UTF-8`, and `clang -fsanitize=address,undefined` (`ASAN_OPTIONS=detect_leaks=1:halt_on_error=1`, `UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=1`).
- **Limits:** `musl-gcc` is not installed on the review host, so the musl static binary link and CentOS 6 / kernel 2.6.32 execution were not run locally. Server-dependent tests (`t2`, `t4`, `t7`, `t9`, `demo_contention.sh`) were not run. `cubrid-static-check` reported 0 changed files because source files live under `cub_ctv/src/` rather than repository-root `src/`.

## Budget

- **Mode:** bounded. No hard cap was enforced; overshoot is possible.
- **Agents:** 4 specialist subagents (3 `Gemini Neon (High)`, 1 `Gemini Hydrogen (High)`) plus coordinator verification/replay. Zero retries or extra agents.
- **Usage:** Per-agent token/time breakdown unavailable from harness telemetry; coordinator reserved and executed clean-copy builds, ASan+UBSan suites, and 10 real-code probes.
