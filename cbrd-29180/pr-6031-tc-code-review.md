# Code Review Report — CUBRID/cubrid-testcases-private-ex#6031 (CBRD-29180 Shell TC)

- **Repository:** `CUBRID/cubrid-testcases-private-ex`
- **Pull Request:** [#6031 — `[CBRD-29180] Add shell testcase for mounting a database right after its server is killed`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6031)
- **Branch / Author:** `tc/pr-9392` (`beyondykk9` commit via `app/cubrid-tc-sync-bot`)
- **Companion Engine PR:** [CUBRID/cubrid#9392](https://github.com/CUBRID/cubrid/pull/9392) (`CHANGES_REQUESTED` at `a8c982e877`, see [pr-9392-code-review.md](pr-9392-code-review.md))
- **JIRA Issue:** [CBRD-29180](https://jira.cubrid.org/browse/CBRD-29180)
- **Reviewed Snapshot:**
  - Base / Merge-base SHA: `develop` / `7a4d14bab017d068b5cc8a2b6c61b118594a95f4`
  - Head SHA: `tc/pr-9392` / `103554d08fba1488c0380bfea9a163534db4b04f`
  - Changed file (1 file, +211/-0): [`shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh)
- **Review Date:** 2026-12-22 (Asia/Seoul)
- **Reviewer:** `vimkim` (coordinator + 2 specialist subagents)

## Verdict and Follow-up

- **Verdict:** `changes-required`
- **Follow-up review required:** `yes` — Blocking testcase-perspective, mutual-exclusion coverage, and shell-runtime defects (`TC-01`–`TC-04`) require script updates, and live CTP execution remains deferred until companion engine PR `#9392` resolves `F-01`–`F-03`.

While `cbrd_29180.sh` follows placement, naming, heredoc quoting, and `xkill_pid` process-isolation rules cleanly, both specialist reviewers independently proved that **all 7/7 verdicts still pass on broken engine locking** (including `#9392`'s confirmed `F-01` double-mount/lockless-mount defect and a `fileio_is_exiting_process()` always-true regression), alongside `start_load` spin/hang hazards and rulebook diagnostic gaps.

---

## Confirmed Findings

### [TC-01] `P1` — Missing live-holder negative control and concurrent-mount / post-start lock verification allow broken locking (`#9392` `F-01`) to pass 7/7

- **Location:** [`cbrd_29180.sh:129-208`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L129-L208)
- **Violated Rules / Invariants:**
  - `shell/rules/test-perspectives.md` ("Cover every scenario and acceptance criterion of the issue, and write in the TC PR why you leave any of them out", "Next to each error scenario, add a positive control", "Check a refused operation by its expected error code or message", "Prove in a verdict that the two operations of a concurrency TC overlapped").
  - Engine PR `#9392` Remarks claim live holders still fail immediately with `ER_IO_MOUNT_LOCKED`, and `#9392` review confirmed `F-01` (multi-waiter double-mount and single-waiter lockless mount).
- **Root Cause & Impact:**
  1. **No live-holder negative control:** Every `csql -S` and `cubrid server start` in `cbrd_29180.sh` runs only *after* `xkill_pid $server_pid`. If `fileio_is_exiting_process()` regresses to always return `true` (e.g., `strtoull` `ERANGE` on 128-signal Linux, `#9392` `F-04`) or `fileio_lock()` fails to reject live holders, all 7/7 verdicts still pass.
  2. **No concurrent-mount mutual-exclusion check & no post-start lock check:** Sections 2 and 3 launch only one mounter at a time (`csql -S` sequentially, `cubrid server start` sequentially), and after `cubrid server start $db` succeeds on lines 167 and 185 the TC never calls `holds_lock "$new_server_pid" "$lgat"`. As demonstrated by `#9392` Probe 1C (`csql -S` returning `FILEIO_LOCKF` with zero `/proc/locks` entries) and PR `#6031`'s own `OK 7/7` result on `a8c982e877`, both single-waiter lockless mount and multi-waiter split-brain pass undetected.
- **Suggested Fix Direction:**
  1. Add a live-holder check after setup: while `cub_server` is running, run `csql -S -u dba $db -c "select 1" < /dev/null` and assert non-zero failure containing `Unable to mount disk volume` and `is in use by user .* on process $server_pid`.
  2. After each `cubrid server start $db` (lines 167, 185), verify `holds_lock` for the newly started `cub_server`.
  3. Add a concurrent-mount check (once `#9392` fixes `F-01`–`F-03`): kill `cub_server` under load, launch two concurrent `csql -S` jobs, and assert exactly one succeeds (`-eq 1`) and the other fails with `ER_IO_MOUNT_LOCKED` (`-eq 1`).

---

### [TC-02] `P2` — Bug-path verdict `lock_held -ge 1` checks pre-start lock state instead of overlap, pools Section 2+3, and lacks required range comment

- **Location:** [`cbrd_29180.sh:158-161`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L158-L161), [`180-185`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L180-L185), [`194-199`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L194-L199)
- **Violated Rules / Invariants:**
  - `shell/rules/test-perspectives.md` ("Put evidence that the TC reached the *bug path* into a *verdict*", "Prove in a verdict that the two operations of a concurrency TC overlapped").
  - `shell/rules/writing-rules.md` ("Compare a count with `-eq`, and use a range only for a count that a restart, a retry, or timing can change, with the reason in a comment").
- **Root Cause & Impact:**
  1. `holds_lock $server_pid $lgat` runs *before* `csql -S` (line 158) and *before* `cubrid server start` (line 182). Especially in Section 3, `cubrid server start` must start `cub_master` first, so the killed `cub_server` can finish exiting before the new `cub_server` ever reaches `fileio_lock()`, yet `lock_held` already incremented (and in Section 3 `wait_until -i 0.01 60 has_ended $master_pid` at line 180 runs *before* `holds_lock`, adding delay before checking `/proc/locks`).
  2. Pooling Section 2 and Section 3 into one `lock_held` counter hides whether Section 3 (`cubrid server start`) ever hit the exiting-holder path.
  3. Line 195 (`if [ $lock_held -ge 1 ]; then`) uses `-ge` without a reason comment explaining timing variability.
- **Suggested Fix Direction:** Check `holds_lock` immediately after `xkill_pid` (before `wait_until` on `cub_master`) or sample `holds_lock` while the mounter process is running in the background; track Section 2 vs Section 3 counts clearly; and add the required reason comment on `[ "$lock_held" -ge 1 ]`.

---

### [TC-03] `P2` — `start_load` spins in a zero-backoff `csql` `fork+exec` loop during recovery, ambushes Section 3 restart, and `cleanup()` calls unbounded `wait $load_pid` first

- **Location:** [`cbrd_29180.sh:60-80`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L60-L80), [`91-101`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L91-L101), [`161-162`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L161-L162), [`185-187`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L185-L187)
- **Root Cause & Impact:**
  1. `touch stop_load` sits inside `stop_load ()` (line 75), which is only called *after* `csql -S` (line 162) and `cubrid server start` (line 187). Throughout crash recovery, the background subshell spins without sleeping, failing `csql -u dba $db` continuously and emitting `set -x` trace spam (`CTP/shell/init_path/init.sh:30` enables `set -x` globally) into `consoleOutput`.
  2. In Section 3 (`line 185`), `start_load` is still active when `cubrid server start` brings the server up, immediately executing new `UPDATE`/`INSERT 20000` queries before `stop_load` runs at line 187.
  3. In `cleanup ()` (line 93), `stop_load` runs an unbounded `wait $load_pid` *before* `cubrid server stop $db` (line 94); if `abort` triggers while `cub_server`/`cub_master` is hung, `cleanup ()` can hang until the 1200 s CI pod timeout, skipping `cubrid deletedb` and `finish`.
- **Suggested Fix Direction:** Create `stop_load` (`: > stop_load`) right after `xkill_pid` (keeping `wait $load_pid` in `stop_load` after recovery), mute `set -x` inside the `start_load` subshell (`2>/dev/null`), and stop/kill stalled server/load processes safely in `cleanup ()` instead of blocking indefinitely on `wait $load_pid`.

---

### [TC-04] `P2` — Weak recovery payload verification and incomplete `.err` log diagnostics (`writing-rules.md`)

- **Location:** [`cbrd_29180.sh:83-89`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L83-L89), [`133`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L133), [`136-138`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L136-L138), [`167`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L167), [`202`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/103554d08fba1488c0380bfea9a163534db4b04f/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh#L202)
- **Violated Rules:**
  - `shell/rules/test-perspectives.md` ("Compare string and binary values themselves, not their length or row count").
  - `shell/rules/writing-rules.md` ("the TC reads every new server `.err` file, not only the latest one", "Pass `write_nok` the log file or a message that shows why the check failed").
- **Root Cause & Impact:**
  1. `select 'ROWS=' || count(*) from t where a <= 100000` can be satisfied by the PK index (`a int primary key`) alone without reading heap pages or validating column `b` (dirtied by `start_load`'s `UPDATE`s).
  2. `add_server_err` inspects only `ls -t ... | head -1` with no baseline, and `abort start0.log` (line 133) + `abort sa_start$i.log` (line 167) omit `add_server_err` completely.
- **Suggested Fix Direction:** Verify `b` column values (e.g. `b in (repeat('x', 180), repeat('y', 180))`) or run `cubrid checkdb $db` in Section 5; baseline `.err` files before each `server start` to capture all new/updated `${db}_*.err` files; and call `add_server_err` on lines 133 and 167 too.

---

### [TC-05] `P3` (Minor / Non-blocking) — Shell writing-rule & quoting hygiene (`lines 34, 118, 130, 158, 180, 182`)

- **Command substitution inside `[ ]` (`writing-rules.md`):** Lines 34 and 130 put `$(...)` directly inside `[ ... ]` (assign to variables with `"${var:-}"` defaults first).
- **Unguarded `cd $db` (`shellcheck SC2164`, line 118):** If `mkdir $db` or `cd $db` fails, `> ../createdb.log` writes outside `cases/` and `cd ..` causes `cleanup ()` to run `rm -rf $db` and `rm -f *.log` in the parent directory. Use `( cd "$db" && cubrid_createdb ... ) > createdb.log 2>&1` or guard `cd "$db" || abort ...`.
- **Unquoted multi-PID expansion (`lines 158, 180, 182`):** If `get_pid` ever emits >1 PID, unquoted `holds_lock $server_pid $lgat` shifts `$lgat` to `$3` so `stat -c %i "$2"` fails silently, and `has_ended $master_pid` checks only `$1`.

---

## Unverified Runtime Risks & Cleared Checks

### Unverified Risks (Live CTP Execution Deferred)
1. **`TC-U01` (Medium — CI pod `tmpfs` growth & unmeasured debug duration):** `start_load` executes `insert into t (b) select b from t limit 20000` for `7 × 10 s` with `checkpoint_every_size=1T` and `data_buffer_size=2G` without deleting rows `a > 100000`. On CI pod `tmpfs` (RAM-backed) and slower debug builds (PR #6031 states ~150 s for release, without stating debug duration), cumulative volume/log growth risks approaching the 1200 s `testcase_timeout_in_secs` limit or pressuring RAM. Capping `t` growth (e.g., updating fixed rows or trimming `a > 100000` between rounds) and recording debug elapsed time mitigates this.
2. **`TC-U02` (Medium — Verdict 6 fast-exit flake):** If `cub_server` exits rapidly in all 7 rounds before `holds_lock` runs, `lock_held` can remain `0` and flake Verdict 6 to `NOK`.

### Cleared Checks
- **`cubrid-tc-rules-check`:** `PASS: 0 error(s), 1 warning(s)` (only `rulebook-sync` meta warning on `writing-rules.md`; format-only checker skips shell logic, audited manually above).
- **Syntax & `sh` compatibility:** `bash -n` and `sh -n` exited `0`; verified `RANDOM`, `local`, `seq`, `$(...)`, `readlink -f`, `stat -c %i`, and `wait_until -i 0.01 60` under `/bin/sh` (`bash` POSIX mode).
- **Placement, naming, metadata, CI pod `/dev/shm` & VM isolation:** `_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh`, JIRA `Correct Error`, quoted heredocs, PR title/body/results, commit message `Add shell testcase for ...`, `/proc/locks` format on Linux `5.14`, `ps -u "$(id -un)"` + `xkill_pid` (no `pkill`), and zero `/dev/shm` usage are all verified sound.
- **Testcase-change checks (`reviewers.md`):** New TC only; does not modify `bug_bts_15330.sh` or weaken existing assertions/answers.

---

## Coverage & Budget Accounting

- **Budget mode:** `bounded` (no hard cap enforced).
- **Agents:** 2 read-only `research` subagents (`reviewer-tc-rulebook` on `Gemini Neon (High)`, `reviewer-shell-runtime` on `Gemini Hydrogen (High)`) + coordinator static checks (`cubrid-tc-rules-check`, `bash -n`, `sh -n`, `shellcheck`). Cross-vendor Claude models were unavailable via `invoke_subagent`; per-agent token usage is `unknown`.
- **Untested scope:** Live CTP execution on `debug` and `release` builds (deferred until companion engine PR `#9392` resolves `F-01`–`F-03` and TC fixes land). See [pr-6031-tc-coverage.md](pr-6031-tc-coverage.md) and [pr-6031-tc-handoff.md](pr-6031-tc-handoff.md).
