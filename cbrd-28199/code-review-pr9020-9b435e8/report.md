# Code review — CUBRID/cubrid#9020 and CUBRID/cubrid-testcases-private-ex#5543 (CBRD-28199)

Goal: a full first review of the engine fix that keeps a standalone (SA) client in perfmon row 1 when an in-doubt 2PC transaction holds a lower transaction index, and of its shell TC (Batch 5 Unit 13).

**Result: no confirmed defects in either PR.** Every per-transaction perfmon index site in the tree now goes through `perfmon_tran_slot`. In SA mode the mapping cannot create an out-of-range index. Server mode is unchanged (identity mapping). The new TC passed 5/5 on a local debug build of the engine head. A coordinator probe also ran `cubrid checkdb -S` and repeated `;.hist on` on the in-doubt database, and both ended with rc 0. Every finding below is P3 or informational and non-blocking.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#9020](https://github.com/CUBRID/cubrid/pull/9020) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5543](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5543) (tc-sync bot, branch `tc/pr-9020`) |
| Base = merge-base | `d4aef363ca9d83a841cbebee210405b77a050a8e` (develop) | `0b75fa1eb639eb0d1a38d1a33f51884ec39de7e6` (develop) |
| Head | `9b435e8933974c874f24b163752711a3b8e26d27` (merge of develop into `aee23af97f51`) | `7109d164d01d877769cd52c550f335347ce2215b` |
| Changed paths | `src/base/perf_monitor.c` (+5/−5), `src/base/perf_monitor.h` (+26/−6), `src/transaction/boot_sr.c` (+1/−1) | `shell/_06_issues/_26_2h/cbrd_28199/cases/cbrd_28199.sh` (new, +227), `.../cases/XaProbe.java` (new, +92) |
| Comparison | `git diff d4aef363… 9b435e89…` | `git diff 0b75fa1e… 7109d164…` |

The author tested `aee23af97f51`. Between that commit and the head, the three engine files are identical (`git diff aee23af97f51 9b435e8933 -- <3 files>` is empty). The companion cubrid-testcases#4808 is a draft with 0 changed files.

## Verdict and follow-up

| PR | Verdict | Blocking | Follow-up review required |
|---|---|---|---|
| #9020 engine | `no-confirmed-findings` | 0 | **no**: all applicable invariants were covered, and no material risk is unverified |
| #5543 TC | `no-confirmed-findings` | 0 | **no**: the P3 items are optional hardening and PR hygiene |

## What changed

SA mode creates perfmon rows for only two transactions: row 0 for the system and row 1 for the client. `boot_client_common` calls `perfmon_initialize (1)` ([boot_cl.c](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/transaction/boot_cl.c#L372-L382)), and `n_trans = num_trans + 1` ([perf_monitor.c](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/base/perf_monitor.c#L3260)).

After restart recovery, an in-doubt 2PC transaction keeps a transaction-table slot (`logtb_rv_find_allocate_tran_index`). So the SA client gets index 2 or higher and reads or writes `pstat_Global.tran_stats` / `is_watching` past the two rows:

- Debug builds assert in `perfmon_stop_watch` at exit, and in `perfmon_start_watch` on `;.hist on`.
- Release builds fail with SIGSEGV in the `memset` in `xboot_unregister_client`.

The fix adds `perfmon_tran_slot ()` ([perf_monitor.h](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/base/perf_monitor.h#L164-L182)). Under `SA_MODE` it maps any index above 0 to 1 and leaves 0 and negative values unchanged. In other modes it returns its argument. Its 12 call sites:

- perf_monitor.c: 988, 1008, 3359, 3393, 3552
- perf_monitor.h: 1056, 1103, 1197, 1306, 1406, 1462
- boot_sr.c: [3633](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/transaction/boot_sr.c#L3633)

## Safety facts and effects outside the diff

1. **No raw per-transaction index remains (shared challenge Q1).**
   - Both engine seats answered Q1 independently: systems with opus, recovery with sonnet. Both reached level 3.
   - A tree-wide `rg` for `pstat_Global.(tran_stats|is_watching|n_trans)` finds exactly the 12 wrapped sites plus loops in initialize/finalize that are not indexed by transaction.
   - Indirect consumers reach these arrays only through the wrapped functions: copy_stats, the trace readers, `collect_exec_stats`, and the px `perfmon_parallel_stats_needed`.
   - `m_px_stats` is indexed per thread. `cubmonitor::transaction_sheet_manager` bounds-checks every access.
2. **In SA the mapping cannot leave the array.** Level 3.
   - f(x) ≤ x, so no index that passed a bounds check before can fail one now.
   - For x ≥ 1, f(x) = 1 < `n_trans`. Every SA `perfmon_initialize` passes `num_trans ≥ 1` (createdb `MAX_NTRANS`, normal 1, `xboot_delete` 1), so row 1 always exists.
   - The client never gets index 0: slot 0 is the system tdes, and allocation picks only slots with `NULL_TRANID`.
3. **Server and CS modes are unchanged.** Level 3 from source, level 4 from objects.
   - The `#else` branch is the identity.
   - In the head debug objects, the server objects compile the helper to an identity. The SA objects compile it to `test`/`cmovg`. The CS object has no symbol (it is an unused `static inline`).
   - CI built debug and release at this head (`gha-ci: build (release)` passed, so the release `-Werror` build is clean).
4. **SA recovery and in-doubt handling are not affected.** Level 3.
   - SA runs `perfmon_initialize` before `boot_restart_server`, and assigns the client index after recovery.
   - During recovery `n_watchers == 0`, and SA has no stats_on "always watching" mode. So no per-transaction row is touched while recovery switches `log_Tran_index` to recovered transactions.
   - The only `always_collect` writer is SERVER_MODE-only.
   - The in-doubt branch survived every SA run: TC case5 and probe step 7 found exactly one `(2PC1)` after the server restart and rolled it back.
5. **The exit path stays balanced.** Level 3 from source, level 5 from execution.
   - `xboot_unregister_client` sets `LOG_SET_CURRENT_TRAN_INDEX (thread_p, tran_index)` before `perfmon_stop_watch` and the `memset`. Both therefore use `perfmon_tran_slot (tran_index)` = row 1.
   - `perfmon_finalize` runs right after on SA shutdown, so zeroing row 1 discards nothing a utility prints later.
   - The `NULL_TRAN_INDEX` guard at boot_sr.c:3562 precedes the `memset`.
6. **SA `ATTACH` gets better.** Level 3, not executed.
   - `log_2pc_attach_client` switches the current index to the in-doubt transaction's index while a watch may be on.
   - Before the fix, `start_watch` and `stop_watch` used different rows, which leaks `n_watchers` or goes out of range.
   - Now both map to row 1, the correct attribution for the single SA user.
7. **No SA threading change.** Level 3.
   - In SA, `LOG_FIND_THREAD_TRAN_INDEX` reads the process-global `log_Tran_index`.
   - SA creates no worker pools: `create_worker_pool` returns NULL, so tasks run inline, and the px, loaddb and online-index pools are NULL. Parallel redo is not linked into SA.
   - With no in-doubt transaction the client was already index 1, so all SA work already used row 1.
8. **HA does not apply.** Level 2-3.
   - `pstat_Global` is process-local and never logged, replicated, or sent over the protocol in SA.
   - copylogdb and applylogdb are `CS_MODE` only. `cub_server` uses the identity mapping.
   - No log, on-disk, or protocol format changes.

## Confirmed findings

None.

## Non-blocking notes

### Engine #9020

- **E-N1 (comment wording, nit).** The helper comment ([perf_monitor.h:171-173](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/base/perf_monitor.h#L171-L173)) says SA keeps "every other index in row 1". The code deliberately returns a negative index (`NULL_TRAN_INDEX`) unchanged so the existing `>= 0` guards still reject it. Suggested wording: "every positive index in row 1; a negative index is returned unchanged".
- **E-N2 (coverage, P3).** `csql -S` with `;.hist on` followed by `ATTACH <gtrid>` to the in-doubt transaction is a real SA path, and the fix makes it balanced (safety fact 6). No TC or probe exercised it. An optional extra case: `;.hist on` → `ATTACH` → `ROLLBACK` → exit with rc 0.
- **OLD-1 (pre-existing, informational, not this PR).** In SERVER_MODE, pstat rows are sized once from `MAX_NTRANS` (boot_sr.c:2200), before `log_initialize`.
  - During recovery, `logtb_allocate_tran_index` may expand the transaction table beyond that size (log_tran_table.c:997-1016).
  - With `stats_on=yes`, the assert-only accessors could then see an index ≥ `n_trans`.
  - Reaching this needs a crash with more unfinished transactions than the restarted `MAX_NTRANS − 1`, for example after `max_clients` was lowered. Source-only and unproven.
  - The server mapping is the identity, so this PR neither introduces nor exposes it.

### TC #5543

- **T-F1 (P3, comment and design).** The script runs `cubrid broker stop` before `xkill_pid` (cbrd_28199.sh:186-187). So the XA connection is already closed when the server is killed, which contradicts the header ("killed while the XA connection stays open") and the XaProbe comment.
  - With `CCI_XA` (`SUPPORT_XA` defaults to true), a prepared branch is deliberately kept as a loose end on disconnect ([boot_sr.c:3614-3625](https://github.com/CUBRID/cubrid/blob/9b435e8933974c874f24b163752711a3b8e26d27/src/transaction/boot_sr.c#L3614-L3625)). The TC therefore works.
  - It cannot pass falsely: case5 aborts with NOK unless exactly one `(2PC1)` remains.
  - Fix: kill the server first and stop the broker afterward, as cbrd_28166 does, or correct both comments.
- **T-F2 (P3, coupling).** Cases 2-4 also require the SA read of the in-doubt-updated row 1001 to return `v = 1`. That ties them to the SA visibility of an in-doubt row (CBRD-27079 / CBRD-28166 behavior), not to this fix.
  - `id + 0` avoids the index path that CBRD-28166 broke, but no comment says so.
  - Suggest reading an untouched row (for example 1002) or `COUNT(*)` in cases 2-4, or a one-line comment on `id + 0`.
- **T-F3 (P3, PR hygiene).** Before merge, the rulebook asks for these PR fixes:
  - Replace the `Draft: TC changes for PR` title.
  - Put the Jira link on the first body line.
  - Pushed `tc/pr-<N>` history is not rewritten, so only the title and body change.
- **Nits:**
  - XaProbe.java keeps the unused `find` mode and the multi-statement split (copied from cbrd_28166).
  - The broker start/wait pair repeats three times.
  - The file mode is 100755, while sibling TCs are 100644.
  - A JVM that dies at start costs the full 120 s wait before abort.

## Coverage and verification

Coverage table: [coverage.md](coverage.md). Manifest: [manifest.md](manifest.md). Reviewer reports: [engine-systems](reviewers/engine-systems.md), [engine-recovery](reviewers/engine-recovery.md), [tc](reviewers/tc.md).

| Check | Revision / config | Result | Evidence |
|---|---|---|---|
| Static check `cubrid-static-check d4aef363 9b435e89` | debug compile DB | cppcheck 0, clang-tidy 0, CPD 0 new; no complexity flag | [evidence/static-check.md](evidence/static-check.md) |
| Head debug build + install | `9b435e8933`, `debug_gcc`, `CMAKE_BUILD_PARALLEL_LEVEL=8` | exit 0 | coordinator build log (local) |
| Focused TC replay (testkit, contained, 1 slot) | engine `9b435e8933` debug + cubrid-jdbc `f747cda06e0c`; TC `7109d164d01d`; CTP `3c2e99197967` | **OK 5/5**, `testkit-focused verify` success | [evidence/head-debug-tc-verify.txt](evidence/head-debug-tc-verify.txt) |
| Earlier replay attempt | same, without the jdbc jar | setup NOK (`XaProbe` compile: `cubrid.jdbc.driver` missing), retained; not a TC or engine defect | same file |
| Coordinator probe: `cubrid checkdb -S` and `;.hist on/off/on` with a branch in doubt | disposable copy of the TC, head debug | **OK 7/7** (both probe steps rc 0) | [evidence/probe-checkdb-hist-verify.txt](evidence/probe-checkdb-hist-verify.txt) |
| CI run [47987195746](https://github.com/CUBRID/cubrid/actions/runs/47987195746) | engine `9b435e8933`, TC `7109d164d01d`, optdebug | `cbrd_28199.sh` PASS (shell shard 12, per cubrid-tcc). Failures `cbrd_28239.sql` (untriaged repeated, 135 PRs in 14 days) and `bug_bts_14565.sh` (strict flaky) are PR-unrelated per cubrid-tc-health | [evidence/tc-health-pr9020.txt](evidence/tc-health-pr9020.txt) |
| `cubrid-tc-rules-check --branch 7109d164… --base 0b75fa1e…` | TC head | exit 0; both files skipped because the checker covers SQL TCs only. The shell TC was reviewed by hand against `shell/rules/` | [reviewers/tc.md](reviewers/tc.md) |

Not run or not covered:

- **Base-build reproduction.** The coordinator did not build the base. That the TC fails on base rests on the author's runs (base debug rc 134, base release rc 139) and on the source path analysis (TC reviewer, level 3).
- **Release and optdebug TC runs.** Not run locally. CI optdebug passed the TC, and CI built release.
- **ATTACH path (E-N2).** Not executed.
- **Two in-doubt branches.** Only one branch (client index 2) was exercised locally. The author ran a one-off two-branch script.

## Unverified risks and dropped candidates

- No material unverified risk remains. OLD-1 is pre-existing and unrelated.
- Dropped or rejected hypotheses (details in the reviewer reports):
  - missed raw-index sites, including ones brought in by the develop merge
  - the mapping turning an in-range index out of range
  - SA multi-thread races on row 1
  - client and system rows crossing
  - a CS-mode or release `-Werror` unused-function warning
  - the `memset` zeroing the wrong row
  - recovery writes into rows that are out of range or attributed to the client
  - an HA contract change
- Candidates dropped by reviewer: engine-systems 0 defects (9 hypotheses rejected), engine-recovery 0 (10 rejected), TC 0 at P1-P2 (3 P3 kept).

## Budget accounting

- Mode: bounded. No user budget was given and no hard cap was enforced, so overshoot was possible.
- Agents: three Claude Code in-process subagents.
  - engine-systems: opus, xhigh
  - engine-recovery: sonnet, xhigh
  - tc: sonnet, xhigh
- All three were interrupted by the 20:20 host restart (memory pressure) and resumed with their transcripts intact. They were not restarted, and no retries counted against new budgets.
- Reported subagent tokens:
  - engine-recovery: 236,734 (resume leg)
  - engine-systems: 197,017 (resume leg)
  - tc: 247,711 (resume leg)
- Pre-restart legs and coordinator usage: unknown. Per-agent attribution beyond these reported totals is unavailable.
- Coordinator verification ran under the server memory guard (`-j8`; free memory checked before the build).
