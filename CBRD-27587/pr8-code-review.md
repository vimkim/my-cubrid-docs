# CUBRID/cubrid-contrib PR #8 — `cub_ctv` code review (CBRD-27587)

- **PR:** https://github.com/CUBRID/cubrid-contrib/pull/8 — `cub_ctv`: viewer for cub_server critical-section state with no SQL connection
- **Issue:** [CBRD-27587](https://jira.cubrid.org/browse/CBRD-27587)
- **Reviewed snapshot:** base `79af716ed407c5f6aa6b4d82cf10f364964f0cef` (main) / head `1d808407ab759989e2dc155754b0266107aa7392`. The merge base is the base.
  - Comparison: `git diff 79af716ed407c5f6aa6b4d82cf10f364964f0cef 1d808407ab759989e2dc155754b0266107aa7392`
  - 125 files, all added (+29,357 lines). One binary (`t9-replay.gif`); no renames, deletions or submodules.
  - Patch SHA-256: `ffb7fa3f31021d3d2f35d8045e72f07cda8ece4418e20e5c69add9084b0a8ffd`.
- **PR moved during the review:** head is now `b0fd5532fede909bc5b97c278bf5f778a791c2cb`, one commit later. That commit changes `ctv_rec.c`, `ctv_term.c`, `ctv.h`, docs and tests (93 lines). The coordinator checked it narrowly; see [Delta to the current head](#delta-to-the-current-head-b0fd553).
- **Review date:** 2026-11-30 (Asia/Seoul)
- **Method:** the `cubrid-code-review` workflow.
  - Five specialist reviewers on disjoint file slices, plus one shared question.
  - The coordinator re-ran every reproduced candidate against the pinned source.

## Verdict

**`changes-required`.** Confirmed: P2 ×4, P3 ×8. The tool is careful and well tested. These held up under every check we ran:

- Layout validation, bounds on target reads, record parser robustness, terminal restore, sanitization and signal handling.
- 1,200 mutated-target runs, about 165,000 mutated or edited records, live runs against a real server, and ASan+UBSan.

Four new defects remain, each reproduced against the real code (P2). Three make the verdict screen, the tool's main output, **name the wrong session or the wrong cause as fact** in realistic situations. The fourth makes a recorded session impossible to replay.

| ID | Priority | Summary |
|---|---|---|
| [THR-1](#thr-1-p2--a-db-user-switch-on-a-kept-cas-connection-puts-the-new-users-name-on-the-old-users-activity) | P2 | A CAS that switches DB user on a kept connection puts the new user's name on the previous user's CS activity |
| [LIVE-1](#live-1-p2--the-window-where-a-stall-ends-names-an-unrelated-session-as-the-holder) | P2 | In the window where a stall ends, an unrelated session is named "the holding session" |
| [LIVE-3](#live-3-p2--connecting-clients-transaction-slot-allocation-is-reported-as-an-engine-daemon) | P2 | Under a connection storm, TRAN_TABLE holds by client request workers are judged "engine daemon, not a session problem" |
| [REC-2](#rec-2-p2--a-recording-with-two-waiters-of-one-transaction-cannot-be-replayed) | P2 | Two queued threads of one transaction (parallel query, 11.5+) make the recording fail to replay |
| P3 ×8 | P3 | [Minor findings](#p3-findings-non-blocking) |

**Follow-up review required: yes.**
- After fixes, re-review THR-1, LIVE-1, LIVE-3 and REC-2 and the code around them.
- Check the unproven waiter-chain risk THR-2 on a contended server.
- These are needed before merge only for the P2 items. The rest is optional evidence.

No hard budget cap was enforced. The details are under [Budget](#budget).

## Confirmed findings

Source links point at the reviewed head `1d80840`. None of the files involved in the P2 findings changed in `b0fd553`, so all four still apply at the current head.

### THR-1 (P2) — a DB user switch on a kept CAS connection puts the new user's name on the old user's activity

**Where**
- [`ctv_frame.c:603-610` `view_identity_seen`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_frame.c#L603-L610) accepts the slot's **current** identity whenever the client pid matches the pid seen at sighting time.
- [`ctv_sampler.c:226` `client_pid`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_sampler.c#L226) and [`act_add`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_sampler.c#L269-L312) key each sighting only by (cs, kind, tran, client pid).

**How it happens**
- a079187 uses the client pid as the slot generation, and states that a reconnect of the same CAS counts as the same client.
- A broker CAS that stays connected to the same DB serves the next application client **in place**. `ux_database_connect` → `au_login` + `db_find_or_create_session` ([develop `cas_execute.c:600-622`](https://github.com/CUBRID/cubrid/blob/develop/src/broker/cas_execute.c)) leads to `logtb_set_current_user_name` on the server (`network_interface_sr.cpp:10651`). That changes `tdes->client` user in place: same transaction slot, same CAS pid.
- Activity of user ALICE sighted earlier in the window is then shown at window end under BOB's identity, with no "previous session" mark.
- On old-ABI (copy-on-write `std::string`) builds the identity cache key (trid + CLIENTIDS bytes) does not change either. The slot keeps showing ALICE for up to 3 windows while memory says BOB, which is the reverse mistake.

**Reproduction**
- Probe: real `ctv_tran.c` + `ctv_frame.c` reading a self-target laid out like `LOG_TDES`/CLIENTIDS, the same pattern as `tests/t31`. Coordinator replay against the pinned source, exit 0:
  ```
  sighting: tran 5 held CS (user then ALICE), cpid recorded = 4242
  view_identity_seen(tran 5, cpid 4242) = 0 (0 = slot's current client, shown as fact)
    -> identity shown for ALICE's sighting: user=BOB program=cub_cas host=brokerhost pid=4242 trid=101
  contrast: slot 5 now pid 5555: view_identity_seen(5, 4242) = 2 (2 = left, pid only)
  ```
  COW variant:
  ```
  window 1: slot 5 shown as user=ALICE pid=4242 trid=101 (memory: BOB)  view_identity_seen=0
  window 2: slot 5 shown as user=ALICE pid=4242 trid=101 (memory: BOB)  view_identity_seen=0
  window 3: slot 5 shown as user=ALICE pid=4242 trid=101 (memory: BOB)  view_identity_seen=0
  window 4: slot 5 shown as user=BOB pid=4242 trid=101 (memory: BOB)  view_identity_seen=0
  ```
- Evidence level: 4 for the tool behaviour. The engine trigger is source level (3); the coordinator checked the `cas_execute.c` path. It was not run on a broker.

**Impact.** The owner line, session panel and verdict name the wrong DB user, and a DBA may act on the wrong application. Brokers shared by several applications or DB users hit this routinely. Neither `limitations.md` ("슬롯 재사용") nor spec 03 names this trigger.

**Fix direction**
- Give each sighting an identity generation that also changes when the user changes in place. For example, hash the CLIENTIDS span (52/196 bytes) at the existing per-transaction re-read rate instead of reading only the 4-byte pid.
- On a mismatch at window end, use the identity remembered from the window start, marked "previous session".
- For COW builds, do not take an unchanged string pointer as unchanged content.
- At minimum, document the limitation.

### LIVE-1 (P2) — the window where a stall ends names an unrelated session as the holder

**Where**
- [`ctv_verdict.c:242-316` `holders_build`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_verdict.c#L242-L316) names the writer seen in the most samples, with no minimum share.
- [`ctv_screen.c:333-336`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_screen.c#L333-L336) prints "inspect the holding session / a client holds it longest".

**How it happens**
- The engine adds acquisition time when a wait ends, so a long stall's loss lands in the window where it is released. That window is already marked `(incl. waits begun earlier)`.
- The writers sampled in that window are typically the released waiters or ordinary traffic.
- The half-occupancy rule from 9f9eb72 does not apply: occupancy is tiny and all of it is writers.
- `limitations.md` documents only the case where no writer is seen (the action becomes "entry rate"). The more likely case, where released waiters hold briefly, is not covered.

**Reproduction.** A window right after a 20-waiter, 30-second stall by tran 5. Tran 9 holds 2 samples and tran 7 holds 1. Real `cs_figures_ranked`, `verdict_compute` and `screen_summary`; coordinator replay, exit 0:
```
where       transaction slots (TRAN_TABLE)                 lost 600.00 s/s (incl. waits begun earlier); no other CS waiting
who         client session tran 9 (cas_9 pid 4009)         held 2% of the window (occupied 3%)
action      inspect the holding session                    a client holds it longest
```
Evidence level 4. Expected: no holder named, or "stall resolved in this window" with the previous window's holder.

**Impact.** In the very situation the tool targets (a stall that just ended), the verdict sends the DBA to an innocent session.

**Fix direction.** When the top CS is `carried`, or the named writer's share is small relative to the loss, do not claim "a client holds it longest". Show "stall released in this window" together with the previous window's holder from the verdict history, or require a minimum hold share before naming anyone.

### LIVE-3 (P2) — connecting clients' transaction-slot allocation is reported as an engine daemon

**Where**
- tran 0 is treated as "engine daemon" in [`ctv_sampler.c:358-363`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_sampler.c#L358-L363), [`ctv_rows.c:146-152` `owner_is_system`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_rows.c#L146-L152), [`ctv_screen.c:200-213`, `:327-330`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_screen.c#L327-L330), and `docs/critical-sections.md:46,313`.

**How it happens**
- `logtb_assign_tran_index` does `LOG_SET_CURRENT_TRAN_INDEX (thread_p, LOG_SYSTEM_TRAN_INDEX)` and then `TR_TABLE_CS_ENTER` (develop `log_tran_table.c:859-861`; 11.4 `:834-836`). It is called from `xboot_register_client` (`boot_sr.c:3307`).
- `csect_enter` records `tran_index = thread_p->tran_index` (`critical_section.c:630`). So every connecting client's TRAN_TABLE hold is recorded as tran 0, by a request worker (pool name `transaction`).
- `holders_build` adds all tran-0 holds into one group, so under a connection storm that group wins and the verdict blames the engine.
- The coordinator checked the engine sequence in the develop source.

**Reproduction.** Probe built with the repo's `ld --wrap` harness pattern (t22): request-worker holds of TRAN_TABLE recorded as tran 0, with two client waiters. Coordinator replay, exit 0:
```
who         engine thread transaction                      held 60% of the window (occupied 60%)
capacity    near the daemon's capacity                     daemon holds 60% -> 40% headroom at 200 entries/s
action      not a session problem -> look at the engine side
                                                           holder is an engine daemon
check       connection rate, pooling
```
The `action` row contradicts the CS's own `check` hint. Evidence level: 4 for the display, 3 for the engine trigger (no connection storm was run).

**Fix direction.** Do not equate tran 0 with a daemon when the owner thread is a request worker. The thread entry type, the `transaction` pool name, or TRAN_TABLE itself distinguishes them. At least, drop "not a session problem" and the capacity row in that case.

### REC-2 (P2) — a recording with two waiters of one transaction cannot be replayed

**Where**
- [`ctv_sampler.c:269-312` `act_add`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_sampler.c#L269-L312) keys a client transaction's activity without the thread (`key_thr = tran <= 0 ? thr : -1`).
- [`:462`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_sampler.c#L462) calls it once per wait-chain hop.
- The reader rejects the result at [`ctv_rec.c:882`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_rec.c#L882) (`a.samples > view.st.samples`).

**How it happens**
- Two threads of the same client transaction waiting in the same CS queue are counted twice per sample.
- In develop/11.5, parallel-query workers share the parent's `tran_index` (`src/query/parallel/px_task_manager.hpp:94`; the coordinator checked this).
- The writer records `samples > window samples`, which contradicts spec 05 ("an entry is never counted twice in one sample"). Replay then stops at that line as a malformed file.
- The live verdict's `waited_pct` can exceed 100% for the same reason.

**Reproduction.** Real `act_add`, writer and reader; 50 samples with two hops of tran 5. Coordinator replay at both `1d80840` and `b0fd553`:
```
act[0]: cs 0 kind 1 tran 5 samples 100 (window samples 50)
record exit=0
W 0 1 5 30 100 4005
cub_ctv: malformed record file at r2-src.rec:7
replay exit=1
```
Evidence level: 4 for the mechanism, 3 for occurrence on a real server (no parallel-query load was run).

**Impact.** The recording is the artifact a DBA sends to support. It becomes unreadable past the first such frame. `tests/t16` covers only tran -1 and distinct trans.

**Fix direction.** Count one sighting per activity key per sample, for example by stamping the sample number in the `ACT` entry. Do not clamp at record time, which would hide the double count.

## P3 findings (non-blocking)

| ID | Summary | Evidence |
|---|---|---|
| LIVE-2 | The verdict's disk/CPU row uses all readings of the holder's **worker thread** for that CS, including holds made for other sessions on the same pooled worker. It reports "disk write latency" for a session whose own holds were all R. This contradicts spec 06 §6.7 ("the thread that `who` named, while it held this CS"). | Coordinator replay: `holder=tran 5 … os.slot=10 D=98% R=2% bound=VB_DISK`; tran 5's own holds were all R |
| TGT-1 | `--trans -i` never ends when the target becomes a zombie or its pid is reused. Table-only live mode checks only that `/proc/<pid>` exists ([`ctv_live.c:194-206`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_live.c#L194-L206)). Sampled modes end at once. | Coordinator replay with a stand-in server: `trans zombie` → still running 12 s after SIGKILL; `trans reap` / `live zombie` → exit 1 |
| TGT-2 | `cub_ctv <db>` refuses as ambiguous when **other OS users** run a server with the same DB name. It lists `--pid` commands for servers the caller cannot read. | Coordinator replay on the review host: `db 'testdb' is served by 3 cub_server processes`, exit 1; `--pid` on another user's server → `Permission denied` |
| DSP-1 | The summary screen scrolls every frame on terminals narrower than 53 columns (en) or 46 (ko). The "terminal too short" notice and the `[sessions]` line are counted as one row each but wrap. This contradicts spec 06 ("스크롤되지 않는다"). | Coordinator replay: `50x24 frames=9 scrolled=9`, `53x24 scrolled=0` |
| DSP-2 | Ctrl-Z when the tool leads an orphaned process group (`ssh -t host cub_ctv -i`, `docker exec -it`): the stop is discarded, so `on_cont` never re-arms. The tool keeps drawing on the main screen in cooked mode with echo on ([`ctv_term.c:379-387`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_term.c#L379-L387)). | Coordinator replay on a session-leader pty: `tool still running after ^Z … alt-screen-enter again: False ICANON=1 ECHO=1` |
| DSP-4 | `tests/t5_replay.sh` and `tests/t14_slot_reuse.sh` fail under `LANG=ko_KR.UTF-8`: they compare English messages without `--en`/`LANG=C`. mhoh3963 raised this at 06d9155; still unfixed. | Coordinator replay: `t5_replay.sh ko exit=1`, `t14_slot_reuse.sh ko exit=1` |
| MSG-1 | `strncasecmp (lang, "ko", 2)` ([`ctv_msg.c:75`](https://github.com/CUBRID/cubrid-contrib/blob/1d808407ab759989e2dc155754b0266107aa7392/cub_ctv/src/ctv_msg.c#L75)) selects Korean for `kok_IN` (Konkani) and similar locales. | Coordinator replay: `LANG=kok_IN.UTF-8` → `기록 파일 /nonexistent 열기 실패` |
| TXT-1 | Bidi controls (U+202A-202E, U+2066-2069) pass `printable_seq_len`, so a client-chosen program or host name can reorder what a DBA sees on a bidi-aware terminal. Hardening. | Coordinator replay: U+202E emitted in `--trans --plain` |

Further items reported by reviewers with level-4 evidence but no coordinator replay, all low impact:
- **DSP-6:** `utf8_cols` counts many wide emoji (U+1F680-1F6FF, U+2705, U+2B50 …) and combining marks as 1 column. Client names containing them misalign the session panel and can add an uncounted row (spec 00 says emoji are 2 columns).
- **TGT-3:** misaligned ELF header tables are UB on a crafted file (UBSan only; harmless on x86-64).
- **REC-3:** `buf_cat` truncation keeps appending after the cut. mhoh3963 raised it earlier.
- **REC-6:** line numbers drift after a line over 16 KB (foreign files only).
- **DSP-3:** test gap. Mutants that allow C0/ESC or C1 output, skip `screen_restore` in `die()`/`on_tstp`, or ignore SIGWINCH all pass the offline suite.
- **Hardening suggestion, not a defect today (TGT-4):** CS fields derived from `stats` (rwlock/owner/tran/queues) cannot be refuted on an idle server. A future layout change would print a writer-held CS as free rather than refusing. The struct is byte-identical from v10.1 to develop.

## Unverified risks

| ID | Risk | Owner / next check |
|---|---|---|
| THR-2 | Stale-head wait chain. If X's queue head is released and re-queues on CS Y before the walk reaches it, the chain shown for X can list Y's waiters (`ctv_thr.c:895-943`). The fix is to re-read X's head after the walk and keep the chain only if it is unchanged. | threads; needs a contended live server, or a self-target harness that moves the head between reads |
| THR-3 | The thread-entry count is fixed by the first successful probe. A probe during boot numbering keeps a partial count for the whole run (`ctv_thr.c:646-703, 751-761`). The transaction side has a recheck; the thread side does not. | threads; t30-style harness with entries numbered after the probe |
| THR-4 | glibc reuses a finished thread's `pthread_t`. Until the 1 s table rebuild, a new worker's hold can resolve to the ended thread's slot or name. This narrows the `limitations.md` wording ("counted without a thread"). | threads; pthread reuse confirmed 4/4 on the host; the wrong-slot case is source only |
| TGT-R1 | `process_vm_readv` addresses a pid, not an mm. After pid reuse, batched gathers in `--trans -i` could read another same-user process. | target; pid namespace with `ns_last_pid` |
| LIVE-R1 | The 128-entry OS table (`OS_MAX`) can fill with about 80 `transaction` workers across several CSs. The named holder's state then degrades to unknown (not wrong). | live; t22-style harness with more than 128 holders |
| REC-R1 | `run_finish` ignores a failed `fclose` of an `[r]`-started record, so a deferred NFS or quota error at quit is silent. | record; `ld --wrap=fclose` |

## Safety facts checked (and held)

| Area | Fact | Evidence |
|---|---|---|
| Layout | `SYNC_CRITICAL_SECTION` (stride 160, stats 152, rwlock 56, owner 136, queues 120/128, tran 144), `SYNC_STATS` and pool chunk offsets match develop and 11.4 (byte-identical from v10.1). Thread entry `tran_index` +28 (develop) / +20 (11.4) is probed exclusively. | Source cross-check; live `--dump` on a develop debug server (`off_tran=28`, `off_status=84`) |
| Wrong layout refused | 400 seeds × 3 modes mutating the CS array and pool in a stand-in server: all exit 0/1, no ASan/UBSan, refusals at I-2/I-3/I-4. Pool cycles, 3000-chunk chains and 2048 names are bounded. | Level 4 |
| Torn CS reads | On exit the engine clears `owner`/`tran_index` before releasing, and on enter it writes `rwlock`, `owner`, `tran_index` in that order. A torn sample therefore shows "system" for one sample and never a previous holder's transaction. | Level 3 (`critical_section.c:626-630, 1413-1417`) |
| Table moves | Transaction table shrinking or growing 300 → 50 → 400 under ASan: clean. t30/t31/t32 pass under ASan. | Level 4 |
| Record parser | 95,000 mutated records + 70,707 single-edit variants × 3 views under non-halting ASan+UBSan: 0 reports, 0 hangs, every refusal with a line number. Writer/reader round-trip of 1,110 random frames: byte-identical. Record files are 0600 and refuse symlinks, hardlinks and FIFOs. | Level 4 |
| Replay == live | 7 time zones (incl. +05:30, −03:30, +14, Lord_Howe DST) × 7 views × snapshot and live on a real server: 98/98 identical. | Level 5 |
| Terminal | All exit paths (q, Ctrl-C, Ctrl-\, TERM, HUP, resize, 0x0, die) restore the terminal. Handlers are async-signal-safe. `pselect` closes the check-then-wait race. Pipe output has no ESC. No escape or OSC injection from 10 string fields × 4 control payloads. | Level 4–5 |
| Timing / cost | Monotonic clock only. Reset detection (`nenter`/`nwait` fall > 4096) as documented. 100/1000/10000 Hz on an idle server: 0.1/0.14/0.25 s CPU per 8 s, RSS about 15 MB, fixed-size tables. | Level 4 |
| Build | 0 warnings (`-Wall -Wextra -Wshadow`, gcc 11 / clang 23). Reproducible binary, identical to the `CTV_VERIFY`-blanked build. LICENSE/NOTICE consistent. | Level 4 |

## Verification run

| Check | Revision | Result |
|---|---|---|
| `./build.sh` (static) | 1d80840 | pass |
| 21 offline shell tests + 6 offline Python tests (t5, t6, t8, t11–t33, check_msg_pairs) | 1d80840 | all pass (`LANG` of the review host) |
| `tests/sanitize.sh` with the system gcc 11 | 1d80840 | **not run**: no libasan/libubsan for that gcc |
| `tests/sanitize.sh` with gcc 16 via a `gcc` shim | 1d80840 | `sanitize PASS: 25 tests … under ASan + UBSan` |
| t5 and t14 under `LANG=ko_KR.UTF-8` | 1d80840 | fail (DSP-4) |
| Live snapshot, `--json`, `--trans`, `--dump`, `-i` (100/1000/10000 Hz), signals in a pty, against a read-only develop debug cub_server | 1d80840 | pass; JSON valid |
| Coordinator replays: THR-1 (2 probes), LIVE-1/2/3, REC-2 (both heads), TGT-1, TGT-2, DSP-1, DSP-2, DSP-4, MSG-1, TXT-1, REC-1 (both heads) | 1d80840 (+ b0fd553 where noted) | reproduced as described |
| Server-dependent tests t2, t4, t7, t9, t10, `demo_contention.sh`, `fuzz_full.sh` | — | not run (need csql, load, a disposable DB) |

## Delta to the current head `b0fd553`

The commit "기록의 프레임 시각을 날짜 범위로 판독, 실행이 쓰는 오프셋은 모두 읽음" changes `ctv_rec.c` (`rec_long`, `ts` range 0..253402300799), `ctv_term.c` (`clock_iso` seconds offset), `ctv.h` (`GMTOFF_MAX` 89999), docs and tests.

- It fixes what two reviewers had found independently at `1d80840` (REC-1 / DSP-5): `ts` = LONG_MAX gave UB in `clock_stamp`/`clock_iso` and an invalid JSON `"time"`. Writer offsets over 14 h were refused by the reader, and seconds-only offsets lost their seconds.
- Coordinator check: the LONG_MAX probes print an invalid date at `1d80840` and are refused at `b0fd553` with `malformed record file at …:4`.
- None of the files behind THR-1, LIVE-1/2/3, REC-2 or the P3 items above changed (`ctv_sampler.c`, `ctv_verdict.c`, `ctv_screen.c`, `ctv_frame.c`, `ctv_tran.c`, `ctv_thr.c`, `ctv_live.c`, `cub_ctv.c`, `ctv_msg.c`, `ctv_text.c`). The `ctv_term.c` change touches only the clock functions, not `on_tstp`.
- The rest of the delta (docs, t6, t33) was not reviewed in depth.

## Coverage

| Area / invariant | Reviewer (model) | Paths | Result |
|---|---|---|---|
| Target resolution, raw reads, layout validation, target selection, JSON/dump | target (Sonnet) | `cub_ctv.c`, `ctv_elf.c`, `ctv_proc.c`, `ctv_mem.c`, `ctv_cs.c`, `ctv_pool.c`, `ctv_dump.c`, `ctv_field.c`, `ctv_sched.c`, `ctv_json.c`, `ctv.h` | complete; TGT-1..4 |
| Thread/transaction tables, probes, client identity, OS state | threads (Opus) | `ctv_thr_probe.c`, `ctv_thr.c`, `ctv_tran.c`, `ctv_os.c` | complete; THR-1..4 |
| Record/replay format, parser, writer, text/message layer | record (Sonnet) | `ctv_rec.c`, `ctv_replay.c`, `ctv_frame.c`, `ctv_text.c`, `ctv_msg.c` | complete; REC-1..6, TXT-1, MSG-1 |
| Sampler, interval statistics, verdict, signals, timing, cost | live (Opus) | `ctv_sampler.c`, `ctv_live.c`, `ctv_verdict.c`, `ctv_present.c`, `ctv_rows.c` | complete; LIVE-1..3 |
| Screen/terminal, build, docs, tests, licensing | display (Sonnet) | `ctv_screen.c`, `ctv_term.c`, `build.sh`, `README.md`, `PR.md`, `docs/**`, `tests/**`, `LICENSE`, `NOTICE`, `.gitignore`, `t9-replay.gif` | complete; DSP-1..7 |
| **Shared question Q1:** can a torn read, slot reuse or thread-entry reuse make the tool name a specific wrong session, client or thread as fact? | threads (Opus) + live (Opus), independent | sampler/frame/tran/thr | threads: **yes**, via the in-place user switch (THR-1). live: not via torn reads or reuse beyond documented limits; the wrong naming it found comes from attribution logic (LIVE-1/2/3). Both agree that torn CS reads cannot produce a previous holder's transaction. The two answers differ only in scope: THR-1 is a reuse path that `live` did not consider. |
| Recovery, HA | — | — | Not applicable: `cub_ctv` is an out-of-process, read-only viewer and writes no engine state, log or replication data. The HA LOG demote interpretation was checked by `live` (holder counting correct). |
| Spec and standards conformance | coordinator | `docs/spec/*` vs code | Spot checks through reviewers; mismatches are LIVE-2, DSP-1, REC-2 (spec 05 claim) and DSP-6 |

**Limits.** No contended or parallel-query server and no connection storm was run, so THR-1, LIVE-3 and REC-2 are proven at the tool level, with the engine trigger from source. No broker was used. No real bidi terminal was used. The server-dependent tests were not run.

**Dropped or merged candidates.**
- REC-1 and DSP-5 were merged; the issue is fixed at `b0fd553`.
- DSP-7 was merged into TXT-1.
- `live` rejected 6 hypotheses with evidence and `threads` rejected 9, among them torn-owner pairing, slot reuse with a new trid, `/proc` stat parsing, and the 3bf93d0 reset rule (superseded by e5dc828).
- Items raised before and declined by the author were not re-reported: the `thr_ids_load` NULL on OOM, CTVREC 5 compatibility, and the signed overflow in the record line-count checks (MANIFEST `open`, harmless).

## Budget

- **Mode:** bounded. The user gave no absolute budget, and no hard cap was enforced.
- **Agents:** five specialist subagents (2 Opus, 3 Sonnet) at xhigh effort, plus the coordinator. No retries and no extra agents.
- **Usage:** per-agent token counts from the harness are about 256K, 307K, 298K, 367K and 301K (about 1.53M in total). Wall time was about 16–32 minutes per agent. Coordinator usage was not measured.
- **Targets:** the per-reviewer target was 60–90 minutes of work. Two reviewers reported slight overshoot (record about 95 minutes, target about 95 minutes), self-reported and unverified.
