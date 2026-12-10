# TC run on PR head (debug_gcc): CUBRID/cubrid#9054 + cubrid-testcases-private-ex#5588

Verdict: PASS. `testkit-focused.py verify --suite shell` reported total=1 success=1 fail=0, and all 12 checks of the case printed OK on the applicable (parallel) path.

## Identity

- Engine worktree: /home/vimkim/gh/cb/CBRD-27460, HEAD 8dc82f6df2b44ac9eb7c162ff3f7447a1eb41349, `git status --short` empty before and after.
- Install: `just install` into /home/vimkim/.cub/install/CBRD-27460/debug_gcc. Exit status 0. Output tail: "Installation completed successfully!" followed by the hint to run `cub-workenv init`.
- `cubrid_rel` (the attempt copy and the install give the same line): `CUBRID 11.5.0 (11.5.0.3298-8dc82f6) (64bit debug build for Linux) (Dec 11 2026 00:35:53)`.
- TC worktree: /home/vimkim/gh/cb/CBRD-27460-pr-5588, HEAD 8e1867f28e557206bb73401e0c2cd0ddeef44e8a, clean, used read-only. Case: shell/_40_guava/cbrd_27460/cases/cbrd_27460.sh (414 lines).
- Host: `nproc` = 80. The case took the applicable path (running_parallelism = 8, not the "not applicable" exit).

## Setup notes

- `just install` alone left the worktree environment uninitialised (`Runtime: build-only`, `CUBRID_DATABASES` unset), and the preflight failed with "CUBRID_DATABASES is not set by the selected CUBRID worktree environment". I ran the step the install output itself prints, `cub-workenv init --worktree /home/vimkim/gh/cb/CBRD-27460 --install /home/vimkim/.cub/install/CBRD-27460/debug_gcc --preset debug_gcc` (exit 0; worktree-private state in .cub-workenv, git status still clean). After that the preflight passed. No `--allow-commit-mismatch`, no CTP fallback.
- Helper: /home/vimkim/gh/my-cubrid-skills/cubrid-common/scripts/testkit-focused.py (byte-identical to the installed copy under ~/.claude/skills/cubrid-common/scripts).
- I ran the testkit in a managed background process and waited for its exit.status (one copy only). It finished in 25 s (cases: 23 s).

## Preflight key lines (raw/preflight.txt)

```
suite=shell
source_head=8dc82f6df2b44ac9eb7c162ff3f7447a1eb41349
source_dirty=no
installed_commit=8dc82f6
commit_match=yes
commit_mismatch_allowed=no
ctp_head=3c2e99197967c0322d5474052d2f2d3e0ac6f7e0  ctp_dirty=no  ctp_behind_origin_develop=0
ctp_init_has_wait_until=yes  ctp_shell_helpers_checked=yes
testkit=/home/vimkim/.local/share/mise/installs/go-github-com-cubrid-systems-cubrid-testkit-cmd-testkit/f01005295d3f664a7b0795c604cfc5f145f35aa7/bin/testkit
testkit_version=cubrid-testkit dev
testkit_sha256=0f7d1bab7c3e083da42d88b520f6002723cd04bceb1655e4ecd41a6c88f520cf
containment=available
source_crash_artifacts=0
env_unset=CUBRID_BROKER_CONF_FILE CUBRID_BUILD_DIR CUBRID_CONF_FILE CUBRID_CUBRID_PORT_ID CUBRID_DOWNLOAD_CACHE CUBRID_RUNTIME_READY
java_home=/home/vimkim/.local/share/mise/installs/java/temurin-8.0.462+8   (no cubrid_java_home line, so CUBRID_JAVA_HOME = java_home)
java_version=javac 1.8.0_462
```

## Attempt

- Attempt dir: /home/vimkim/tk/r9054a (new; first and only attempt). Contains cubrid/ and CTP/ copies, a fresh empty cubrid/databases (the copied one is kept as copied-databases), home/, conf/shell.conf, expected-cases.txt, run.log, exit.status, verify.out.
- Crash quarantine: `crash_artifacts_quarantined=0` (nothing to move). CTP/result was emptied before the run.
- prepare-config output: config_sha256=ecc2e71fab13a12a1ada5d75e67f730fcbee21eaac496f604e326c28ee460e35, expected_list_sha256=4cb27cc0a502f98ae6d46047893a996fe3c797f6ae7aea854da812a64b1f395d, case_count=1.
- Effective config (raw/shell.conf): parallel_slots=1, scenario_disk=on, scenario=/home/vimkim/gh/cb/CBRD-27460-pr-5588/shell, feedback_type=file, testcase_retry_num=0, test_continue_yn=false, testcase_update_yn=false, testcase_workspace_dir= and scenario_ram_mb= empty, testcase_timeout_in_secs=1200, testcase_exclude_by_macro=LINUX_NOT_SUPPORTED, testcase_from_file=/home/vimkim/tk/r9054a/expected-cases.txt.
- Expected list (one line): /home/vimkim/gh/cb/CBRD-27460-pr-5588/shell/_40_guava/cbrd_27460/cases/cbrd_27460.sh
- Pre-run environment check (all resolved to the attempt copy): CUBRID=/home/vimkim/tk/r9054a/cubrid, `command -v cubrid` = /home/vimkim/tk/r9054a/cubrid/bin/cubrid, `cubrid_rel` = 11.5.0.3298-8dc82f6, CUBRID_TMP=/home/vimkim/tk/r9054a/cubrid/tmp (33 chars), JAVA_HOME = CUBRID_JAVA_HOME = Java 8 path above, CCACHE_DISABLE=1.

Exact command (from raw/run.sh, after `cd /home/vimkim/gh/cb/CBRD-27460; eval "$(direnv export bash)"`):

```
env -u CUBRID_BROKER_CONF_FILE -u CUBRID_BUILD_DIR -u CUBRID_CONF_FILE -u CUBRID_CUBRID_PORT_ID -u CUBRID_DOWNLOAD_CACHE -u CUBRID_RUNTIME_READY \
  CCACHE_DISABLE=1 HOME=/home/vimkim/tk/r9054a/home CUBRID=/home/vimkim/tk/r9054a/cubrid \
  CUBRID_DATABASES=/home/vimkim/tk/r9054a/cubrid/databases CUBRID_TMP=/home/vimkim/tk/r9054a/cubrid/tmp \
  CTP_HOME=/home/vimkim/tk/r9054a/CTP JAVA_HOME=<temurin-8> CUBRID_JAVA_HOME=<temurin-8> \
  PATH=/home/vimkim/tk/r9054a/CTP/bin:/home/vimkim/tk/r9054a/CTP/common/script:/home/vimkim/tk/r9054a/cubrid/bin:$PATH \
  LD_LIBRARY_PATH=/home/vimkim/tk/r9054a/cubrid/lib:$LD_LIBRARY_PATH \
  TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1 <testkit path from preflight> shell -c /home/vimkim/tk/r9054a/conf/shell.conf \
  > /home/vimkim/tk/r9054a/run.log 2>&1
```

- Runner exit: 0 (raw/exit.status). Started 2026-12-11T00:41:34+09:00; testkit reports `ELAPSE TIME: 25 seconds`.
- run.log summary: Total Case:22, Total Execution Case:1, Total Success Case:1, Total Fail Case:0, Total Skip Case:21. The 21 skips are all `[SKIP_BY_MACRO]` entries of other corpus cases (not selected by testcase_from_file; listed in feedback.log and the XML as "Skipped by macro"), as the contract allows. `[OK]: .../cbrd_27460.sh 23670 EnvId=local[slot0]`.

## Verify output (raw/verify.out)

```
suite=shell
total=1
success=1
fail=0
result_dir=/home/vimkim/tk/r9054a/CTP/result/shell/current_runtime_logs
```
`verify` exit status: 0.

## Per-check lines from the case result (feedback.log / test_local.log)

```
cbrd_27460-1 : OK  running_parallelism = 8
cbrd_27460-2 : OK  running_parallel_settings
cbrd_27460-3 : OK  index_and_heap_shape
cbrd_27460-4 : OK  create_index_runs_in_parallel : parallel 5
cbrd_27460-5 : OK  watched_create_index_counts_workers : data_page_fetches 41179 of statdump growth 41179
cbrd_27460-6 : OK  serial_reference_runs_with_parallelism_0
cbrd_27460-7 : OK  traced_index_capacity_counts_workers : trace fetch parallel='2892' serial='2896'
cbrd_27460-8 : OK  traced_heap_capacity_counts_workers : trace fetch parallel='3380' serial='3368'
cbrd_27460-9 : OK  watched_traced_index_capacity_counts_workers : trace fetch parallel='2892' serial='2896', exec fetch parallel='2914' serial='2918'
cbrd_27460-10 : OK  watched_traced_heap_capacity_counts_workers : trace fetch parallel='3380' serial='3368', exec fetch parallel='3402' serial='3390'
cbrd_27460-11 : OK  server_did_not_restart
cbrd_27460-12 : OK  no_coredump_or_assert
```
No NOK line. 12 of 12 OK.

## Measured numbers

| Measurement | Parallel (parallelism=8) | Serial (parallelism=0) | Ratio (range required 0.9 .. 1.1) |
|---|---|---|---|
| Traced SHOW INDEX CAPACITY, SCAN-line fetch | 2892 | 2896 | 0.9986 |
| Traced SHOW HEAP CAPACITY, SCAN-line fetch | 3380 | 3368 | 1.0036 |
| Watched+traced index capacity: trace fetch | 2892 | 2896 | 0.9986 |
| Watched+traced index capacity: SHOW EXEC STATISTICS data_page_fetches | 2914 | 2918 | 0.9986 |
| Watched+traced heap capacity: trace fetch | 3380 | 3368 | 1.0036 |
| Watched+traced heap capacity: SHOW EXEC STATISTICS data_page_fetches | 3402 | 3390 | 1.0035 |

- CREATE INDEX i_c (watched session, parallel phase): SHOW EXEC STATISTICS data_page_fetches = 41179; `cubrid statdump` Num_data_page_fetches grew 0 -> 41179 over the session. Ratio 1.0000 (required 0.95 .. 1.01). Statdump showed exactly 0 before the CREATE INDEX (the pre-step `cubrid vacuumdb -S` held).
- CREATE INDEX parallel degree: server error log line `btree_sort: ... parallel 5` (required N >= 2). Shape controls: running_parallelism=8, max_parallel_workers=100, parallel_scan_page_threshold=1, parallel_index_build_page_threshold=64; i_b height=3, Num_non_leaf_page=12, Num_total_page=720; t heap Num_pages=837.
- Serial phase: paramdump showed parallelism=0. cub_server pids stayed 908 (parallel phase) and 1298 (serial phase), so there was no unplanned restart.
- Absolute fetch counts are about 4x the release-build figures quoted in the TC header (index 724/725, heap 845/842, CREATE INDEX 9281). The same factor appears on the serial path (parallelism=0, which does not use the merge), so it comes from this build or setup, not from the merge. I did not investigate the cause. It does not change the verdict: the parallel and serial counts agree within 0.4 %.

## Cores and asserts

- No core or crash artifact: no `core*` file under the attempt (find over the attempt tree returned nothing), no cubrid/log/coredump, no crash-quarantine dir. The case's own check printed `core_before=0`, `core_after=0`, `bad_lines=0` (no "Assertion ... failed" or "FATAL ERROR" line in the server error log delta). This is a debug build, so a failed assert would have aborted the server and left a core.
- No ERROR in the case's csql logs for the load or the CREATE INDEX (the case checks `grep ERROR` in both and passed).

## Limits of this evidence

- The case removes its own working files (load.log, create_index.log, the per-statement SHOW TRACE logs, server error-log copies) in its cleanup, and the testkit cleans $CUBRID/log afterwards. The per-check numbers above come from the case's own xtrace in test_local.log and from feedback.log. The SHOW TRACE text itself is not retained.
- This is one run, on the PR head only. I did not run the case on develop without the fix (the TC header cites NOK numbers for that), so this run shows the case passes with the fix, not that it fails without it.

## Raw files (local only, not published)

Kept in the local review run directory `pr-9054-8dc82f6df2b4/evidence/tc-run-raw/`:

check_local.log, current_task_id, dispatch_tc_ALL.txt, dispatch_tc_FIN_local.txt, feedback.log, main_snapshot.properties, test_local.log (xtrace of the case), test-shell.xml, test_status.data, run.log (testkit combined output), exit.status, verify.out, expected-cases.txt, shell.conf, preflight.txt, start.time, prep.sh and run.sh (the setup and run scripts used). Source: /home/vimkim/tk/r9054a/CTP/result/shell/current_runtime_logs and /home/vimkim/tk/r9054a.
