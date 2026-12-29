# TC PR #5794 second re-review: T5–T7 resolved, 16/16 OK on develop debug and release

Goal: re-review [CUBRID/cubrid-testcases-private-ex#5794](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5794) (`[CBRD-27093] Revise and extend testcase for cbrd_27093`, author `sjkimxxx`) after the two commits addressing T5, T6, and T7 from the [previous re-review](tc-pr5794-rereview.md).

**Result: no confirmed defects remain (`no-confirmed-findings`), ready to approve.** All three prior findings (T5 P2, T6 P3, T7 P3) are resolved. On current `CUBRID/cubrid` `origin/develop` (`bcb3b0425e30dbf33dd16abe0834c2f63bf4fe18`, which includes `CBRD-29158` and recent storage changes through `CBRD-28849`), the testcase passes `16/16 OK` in both `debug_gcc` (`168.37s`) and `release_gcc` (`114.98s`) under contained native `cubrid-testkit` execution.

## Snapshot

| Item | Value |
| --- | --- |
| PR | [CUBRID/cubrid-testcases-private-ex#5794](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5794) (`develop` <- `cbrd27093_tc_extend`) |
| Head | `322f32e7f7a717f09d729e64cd6f83870a2f6448` |
| PR base / merge-base | `5978ee0f5a3db03347472efc4a743201eb40e640` / `e19c1ae4db2374edd2791ffff3c794dfe41693f4` |
| Previously reviewed head | `af153145ca3691b0faa608c29d7df2a2eaa573be` (2 commits since then: `004f1ef6a`, `322f32e7f`) |
| Delta comparison | `git diff af153145ca3691b0faa608c29d7df2a2eaa573be 322f32e7f7a717f09d729e64cd6f83870a2f6448`, SHA-256 `228ae871479e046bc95a8f882445ab6dd849d94559d8be03de1bdc53663e33ba` (+19/−7) |
| Full PR comparison | `git diff e19c1ae4db2374edd2791ffff3c794dfe41693f4 322f32e7f7a717f09d729e64cd6f83870a2f6448`, SHA-256 `2c0dda32ae8c0e0fe0c6ad3a0339f313c6e8dda0c475f5cdb4952e52a403c99f` |
| Changed path | `shell/_06_issues/_26_2h/cbrd_27093/cases/cbrd_27093.sh` (+1391/−317), no other file |
| Engine verified | `CUBRID/cubrid` `origin/develop` `bcb3b0425e30dbf33dd16abe0834c2f63bf4fe18` (`debug_gcc` and `release_gcc`) |
| Date | 2026-12-29 KST |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Confirmed findings: 0 (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0).
- **Follow-up review required:** `no`. Every item identified in the prior re-review is verified fixed and no new regression or rulebook violation was introduced.

## Confirmed findings

None.

## Disposition of prior findings (T5–T7)

| Prior Finding | Commit | Verification | Disposition |
| --- | --- | --- | --- |
| **T5 (P2)**: `case12` fails (`archives 0 -> 0`) on builds with `CBRD-29158` because the running server still had `log_max_archives=0` | `004f1ef6a` (`cbrd_27093.sh:1116-1133`) | `case12_sa_backup_remove_archive` declares `local max`, executes `SET SYSTEM PARAMETERS 'log_max_archives=2147483647'`, and verifies via `param_value "$db" log_max_archives` before generating archives and running `;checkpoint`. `PRM_NAME_LOG_MAX_ARCHIVES` is `PRM_FOR_SERVER \| PRM_USER_CHANGE`, so the running server short-circuits `logpb_remove_archive_logs_exceed_limit` while leaving archives for `backupdb -S -r`. Live runs on `bcb3b0425e` (which includes `3ef468504d`) pass `cbrd_27093-12 : OK` in both debug and release. | **Resolved** |
| **T6 (P3)**: `case15` counted `DWB_CREATE` only in `$ev` (source DB), missing `case15.dst.ev` (copy DB) | `322f32e7f` (`cbrd_27093.sh:1290-1291`) | Updated to `dc=$(( $(ev_count $ev DWB_CREATE) + $(ev_count case15.dst.ev DWB_CREATE) ))`. Synthetic strace probe using `trace_events` and `ev_count` extracted from the pinned script confirms copy-only `_dwb` creation produces `src_dc=0 dst_dc=1 combined_dc=1` (fails `dc -eq 0`), source-only produces `combined_dc=1`, and clean copy produces `combined_dc=0`. `case15.dst.ev` is cleaned by `remove_files()` (`*.ev`). | **Resolved** |
| **T7 (P3)**: `case11` comments described only the pre-`CBRD-29158` archive deletion wakeup | `004f1ef6a` (`cbrd_27093.sh:1048-1051,1084-1085`) | Comments now accurately describe both next-archive-creation deletion and checkpoint-release/periodic deletion under `CBRD-29158`. Source check confirms `_lgar000` remains protected by `last_arv_num_for_syscrashes == 0` until the traced checkpoint writes `CK_HDR`, `CK_FSYNC`, and post-sync `hdr2` before waking archive removal. | **Resolved** |

## Compatibility with recent `origin/develop` engine commits

Because 30+ commits landed on `CUBRID/cubrid` `develop` between the prior baseline (`b702ce4075`) and `bcb3b0425e` (including storage/log changes `CBRD-28849` `f23fbb06bf`, `CBRD-27626` `2c7a23d0fa`, `CBRD-28851` `143222b4f1`, `CBRD-29131` `90f034edb3`, `CBRD-29180` `ec98e94c48`, `CBRD-28873` `111a57718a`, and `CBRD-29016` `531e34d0c7`), we audited those paths against all 16 cases and re-ran the full script on both `debug_gcc` and `release_gcc`:

- **`CBRD-28849` (`f23fbb06bf`)**: `disk_format` calls `dwb_synchronize` on `prev_vdes` when adding a permanent volume (`case5` sees `ds >= 1`, still OK), and `fileio_format` uses direct writes only when `dwb_is_created()` is already true (`case7` creates DWB *after* `fileio_format` and all other cases run with `DWB=0`, so `case7`'s `DWB_CREATE` -> `fdatasync` -> `DWB_SYNC` window is unaffected).
- **`CBRD-27626` (`2c7a23d0fa`)**: Permanent volumes with temporary data purpose (`addvoldb -p temp`) skip runtime syncs, whereas auto-extended permanent volumes created by this TC keep `DB_PERMANENT_DATA_PURPOSE` (`disk_manager.c:2101`).
- **`CBRD-28851` (`143222b4f1`)**: `logpb_rename_all_volumes_files` still calls `pgbuf_flush_all`, `dwb_synchronize`, `fileio_dismount`, and `fileio_rename` in order for `case16`.
- **`CBRD-29016` (`531e34d0c7`)**: Every `cubrid <util>` invocation in `cbrd_27093.sh` matches `ua_Utility_Map` argument limits.

## Safety facts and effects outside the diff

| Fact | Evidence |
| --- | --- |
| `case12` executes `SET SYSTEM PARAMETERS 'log_max_archives=2147483647'` before generating archives and running `;checkpoint`, preventing `CBRD-29158` from deleting archives before `backupdb -S -r` while preserving `backupdb -S -r`'s bug-path sync check | Source (`system_parameter.c`, `log_page_buffer.c:6412-6426`); live `debug_gcc` and `release_gcc` runs on `bcb3b0425e` (`16/16 OK`, Level 5) |
| `case15` rejects `DWB_CREATE` on both source (`db27093`) and copy (`db27093_copy`) without leaking `case15.dst.ev` or database artifacts | Synthetic strace probe (`src_dc=0 dst_dc=1 combined_dc=1`) + live runs + `remove_files()` (`*.ev`) / `drop_copies` (Level 4/5) |
| All 16 cases remain compatible with `origin/develop` `bcb3b0425e` in both debug and release builds | Live contained native `cubrid-testkit` shell runs on `debug_gcc` and `release_gcc` (Level 5) |
| Prior fault-injection verification of cases 1–16 (individual sync switches and pre-fix control) remains applicable to unchanged cases 1–11, 13–14, 16 | Prior re-review report (`af153145ca`, unaffected outside `case11` comments, `case12` setup, and `case15` `dc` counter) |

## Verification and rulebook checks

### Live `cubrid-testkit` runs on `CUBRID/cubrid` `origin/develop` (`bcb3b0425e`)

| Build Preset | Runner / Mode | Result | Duration | Verdicts |
| --- | --- | --- | --- | --- |
| `debug_gcc` | `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1` (`scenario_disk=on`, `parallel_slots=1`) | `PASS` (`RUNNER_EXIT=0`, `total=1, success=1, fail=0`) | `168.37s` | `cbrd_27093-1 : OK` .. `cbrd_27093-16 : OK` (`16/16`) |
| `release_gcc` | `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1` (`scenario_disk=on`, `parallel_slots=1`) | `PASS` (`RUNNER_EXIT=0`, `total=1, success=1, fail=0`) | `114.98s` | `cbrd_27093-1 : OK` .. `cbrd_27093-16 : OK` (`16/16`) |

`testkit-focused.py preflight` and `verify` confirmed exact commit match (`source_head=bcb3b0425e30dbf33dd16abe0834c2f63bf4fe18`, `installed_commit=bcb3b04`, `commit_match=yes`, `source_crash_artifacts=0`), Java 8 (`1.8.0_462`), clean review worktree (`## CBRD-27093`), and zero failures.

### Synthetic T6 probe

Extracted `trace_events` and `ev_count` directly from `cbrd_27093.sh` at `322f32e7f7` and fed synthetic `openat(..., O_CREAT)` lines:
- `copy_dwb` (`db27093_copy/db27093_copy_dwb` created): `src_dc=0 dst_dc=1 combined_dc=1` (correctly caught)
- `src_dwb` (`db27093/db27093_dwb` created): `src_dc=1 dst_dc=0 combined_dc=1`
- `no_dwb` (no DWB created): `src_dc=0 dst_dc=0 combined_dc=0`

### Rulebook and syntax checks

- `bash -n shell/_06_issues/_26_2h/cbrd_27093/cases/cbrd_27093.sh`: exit `0`.
- `cubrid-tc-rules-check --repo ... --branch HEAD --base origin/develop`: `PASS: 0 error(s), 1 warning(s)` (warning at line 1366 for `cubrid_createdb "$@"` is a false positive because `--db-volume-size=20M --log-volume-size=20M` are passed on line 1367).
- Manual audit against `shell/AGENTS.md` and `shell/rules/` at `origin/develop` (`133e297b8`): PR title (`[CBRD-27093] Revise and extend testcase for cbrd_27093`), first-line Jira link, commit prefixes (`Revise testcase for ...`, `Extend testcase for ...`), local scoping, quoting, and cleanup all conform.
- **Informational note on PR body (non-blocking):** In "이 TC에 넣지 않은 것", `CBRD-28873` (`111a57718a`, Dec 28) and `loaddb --no-logging-index` removal (`637375a93c`) have since merged to `develop`; the script itself (line 60 comment) remains accurate and unaffected.

## Coverage and limits

- **Coverage:** complete for the delta (`004f1ef6a`, `322f32e7f`) and live `origin/develop` debug/release compatibility; Concurrency and HA are not applicable (single shell testcase file).
- **Limits:**
  - Executed in a contained native `cubrid-testkit` slot as uid 0 on disk, not inside the CI container (`cubridci/cubridci:test_rl8.10` on tmpfs) or VM daily; this PR has no linked engine PR, so there is no `gha-ci` run.
  - Pre-fix engine builds (`ff87eb738e`) and per-sync fault-injection switches were not re-built/re-run in this pass; those paths were verified in the prior reviews (`97b002e45f` and `af153145ca`) and the 2-commit delta does not weaken any check.

## Unverified risks and dropped candidates

None.

## Budget accounting

- **Mode:** bounded default (`hard_cap_enforced: false`).
- **Allocation:** 1 specialist Testcase Delta Reviewer subagent (`research`, Gemini Neon XHigh) + coordinator verification (synthetic T6 probe, rulebook check, and disposable `debug_gcc` + `release_gcc` builds and native `cubrid-testkit` runs on `origin/develop` `bcb3b0425e`).
- **Usage:** subagent token/time telemetry unavailable; completed in 1 reviewer turn and 2 coordinator test runs without retries or overshoot.
