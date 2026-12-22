# TC PR #5480 re-review: `cbrd_27921` at head 475ccb583

Goal: decide whether CUBRID/cubrid-testcases-private-ex#5480 can still be approved after the author's follow-up to the first review ([pr8973-review.md](pr8973-review.md)). Written for the PR author and reviewers. Analysis date: 2026-12-22 (Asia/Seoul).

**Result:** no confirmed defect. All earlier notes are handled. The revised TC passes with the engine fix, and is NOK without it on release and debug builds.

- **Verdict:** `no-confirmed-findings`, blocking count 0.
- **Follow-up review required:** no.
- **Optional:** three P3 notes on the TC (N-1 to N-3).

## Snapshot

| Item | Value |
| --- | --- |
| TC PR | CUBRID/cubrid-testcases-private-ex#5480, `develop` ← `tc/pr-8973`, author hornetmj |
| Head | `475ccb583d1863098d700e59a073164b84b2fdb7` |
| Base / merge base | `b1c423b742e5bca2df3aac4d3fbe7d8dab8f630a` (same commit) |
| Comparison | `git diff b1c423b742e5bca2df3aac4d3fbe7d8dab8f630a 475ccb583d1863098d700e59a073164b84b2fdb7`, SHA-256 `c4f32815466cb3c8343f07223b9d1f50db0600ba34c30a899f5c338f9defb416` |
| Changed paths | 3 new files in `shell/_06_issues/_26_2h/cbrd_27921/cases/`: `.sh`, `.c`, `.answer` |
| Delta since the last approval | `c8c08f138acd118d58e4acb75afac54cdd1ed321..475ccb583`: `.sh` and `.c` only. The answer file is unchanged |
| Engine PR | CUBRID/cubrid#8973, open, head `efb6b6163877bca9cbdc39dd1ceb69a7a82487d5` |

The engine head moved since the first review because the author merged `develop`. The PR's own change is still the same edit in `log_manager.c` and `flashback.c`: `dml_type` now follows `rec_type`, and the assert is gone.

## Earlier review items

| Item | Status at 475ccb583 |
| --- | --- |
| Leftover `listdrv`, `*_temp_diff` | Fixed in the final `rm -f` |
| Extraction timeout (-6) was fatal | Fixed: retried until the 120 s deadline. Probed, see below |
| Start time depended on a record in the next second | Fixed: taken before `cubrid server start` |
| `createdb`, `server start`, `xgcc` unchecked | Fixed: each failure calls `write_nok <log>`, cleans up, calls `finish` and exits |
| Misplaced C collation comment | Fixed |
| `xgcc` library order | Fixed |
| Default PR title and body | Fixed |

The three inline threads have author replies and were already resolved when this review read them. This review resolved none.

## Why the delta is safe

Engine paths are at `efb6b6163877bca9cbdc39dd1ceb69a7a82487d5`.

- **Retry after -6.**
  - `cubrid_log_extract` returns before it writes back the caller's LSA.
  - The server returns the timeout from its empty-queue wait (`cdc_make_loginfo`, `log_manager.c:18219-18231`), before it changes consumer LSAs, buffers or the queue.
  - The next call therefore asks for the same position. Nothing is lost or repeated.
- **Earlier start time.**
  - `cdc_get_lsa_with_start_point` starts at the first commit, abort or HA dummy record at or after the given time.
  - Server boot logs such a record before any client connects, so `create class t1` is always in range.
  - Records from the end of `createdb` or from server boot concern system classes, which CDC skips.
- **Abort paths.** The CTP functions and the `cubrid` wrapper return the command's exit status. A run with a missing source file, an unknown database and a duplicate `createdb` returned 1 in each case.
- **Detection.** The answer file and the full-output comparison are unchanged, so no check became weaker.

## Checks run

| Check | Engine | TC | Result |
| --- | --- | --- | --- |
| Engine CI `test_shell`, [run 50305535086](https://github.com/CUBRID/cubrid/actions/runs/50305535086), optdebug | #8973 head `efb6b6163877`, merged build `1f1f159e5c65` | `475ccb583` plus the develop pin | **OK**, 7.9 s |
| Local run without the fix, release | `fdad85247adaadaca0e1935d95ff1b6ab13425d3` | `475ccb583` | **NOK as intended**: t1, t3, t5 and t7 give `3`; the flashback line is empty |
| Local run without the fix, debug | same commit | `475ccb583` | **NOK as intended**: the server aborts at `assert (rec_type == LOG_SUPPLEMENT_TRIGGER_UPDATE)` in `cdc_log_extract` (`log_manager.c:12192`) |
| -6 probe, old extractor (`c8c08f138`) | same commit, release | probe | Fails after 2 s with `cubrid_log_extract: -6` |
| -6 probe, new extractor (`475ccb583`) | same commit, release | probe | Passes 8 rounds of -6, then prints `t_a 0 4` and `EXTRACT_END` |
| `cubrid-tc-rules-check` | n/a | `475ccb583` | 0 errors, 6 warnings: 4 commit subjects, the `sleep 1` comment (N-1), checker sync |

Notes on these runs:

- Commit `fdad85247` is a CBRD-29075 topic build on a December develop, with a broker change of its own. It still has the old assert and `CDC_TRIGGER_INSERT` code.
- Local runs used native `cubrid-testkit` in containment, with disposable copies of the install and CTP `3c2e9919`.
- The -6 probe shortens the extraction timeout from 10 s to 1 s and the deadline from 120 s to 25 s, and counts -6 rounds. The control flow is unchanged.
- An earlier probe with the real 10 s timeout did not reach -6: an idle server still logs a time record each second. The retry is therefore a safeguard that seldom runs.
- The first local attempt stopped at setup because `ip` was not on `PATH`. It says nothing about the TC.
- The testkit result verifier could not parse the XML of the two NOK runs because of invalid characters in the captured log. Those verdicts come from the testcase log and its diff.

## Optional notes (P3, non-blocking)

- **N-1. `sleep 1` has lost its purpose** (`cbrd_27921.sh:43`). It used to push the start past `createdb`. Now it follows `stime`, so it separates nothing, and the shell writing rules ask for a reason comment on a fixed sleep. Remove it, or move it above `stime=` with a comment to keep the end of `createdb` out of range.
- **N-2. A run that retried can leave a log file** (`cbrd_27921.sh:111`). `cubrid_log` writes `<db>_cubridlog_<time>.err` in `cases/` when a call returns an error. Adding `*_cubridlog_*.err` to the `rm -f` covers it. Source argument only.
- **N-3. The new C comment is slightly off** (`cbrd_27921.c:110-111`). With no item ready the server waits and answers -6. An empty list with `CUBRID_LOG_SUCCESS` comes only from a bundle with zero items. The code handles both.

## Coverage

| Path or invariant | Reviewer | Result |
| --- | --- | --- |
| `.c`: retry, bounds, API use | tc (sonnet), coordinator | Safe. Source and probe |
| `.sh`: start time, abort paths, cleanup | tc, coordinator | Safe. Source and runs. N-1, N-2 |
| `.answer`: unchanged, detects the bug | tc, coordinator | Confirmed by the NOK runs and the CI pass |
| Engine change in #8973 | [First review](pr8973-review.md) | Net change is the same. Not reviewed again in full |

- **Not run:** a local build of the engine PR head (CI covers it), and a real 10 s stall of the CDC producer.
- **Dropped candidates:** lost or repeated items after a retry, an unbounded loop, an `unknown` t1 row, and swallowed exit codes. Each was disproved in source or by a run.
- **CI status on the TC PR:** `tc-sync-bot: merge-guard` shows a failure by design. It says the bot merges this PR after CUBRID/cubrid#8973 merges.
- **Budget:** bounded default with no hard cap. One reviewer agent for a small delta: about 9 minutes against a 10-minute target, 296k tokens as reported. Coordinator usage was not measured.
