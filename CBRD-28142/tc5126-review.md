# Code review — cubrid-testcases-private-ex#5126 (CBRD-28142 shell TC)

**Goal.** Review the TC PR that adds `shell/_40_guava/cbrd_28142`. The test checks that a backup taken while `vacuum_disable=yes` keeps every log archive. The review covers three questions:

- Does the TC pass with the engine fix (CUBRID/cubrid#8721) and fail without it?
- Are its cleanup, time cost, disk cost and determinism acceptable?
- Did the new head `d81e28b0b9` resolve the TC comments of the earlier review ([pr8721-review.md](pr8721-review.md), T1–T3 at TC `82dbac26b0`)?

**Most consequential result.** No confirmed defect. The new `-C` setup now reproduces the original online-backup defect on its own, and it does so in both build types:

- **Release base:** `[C archives]` is NOK. Source archives `3 4 5 6 7`, restored archives `7` only.
- **Debug base:** `backupdb -C` fails with FATAL `unable to find log page 0`.
- **Engine PR head:** the test passes 8/8 in both debug and release.

T1 (no independent `-C` detection) and the first half of T3 (exact list equality) are resolved. Two small items remain from the earlier review (N1, N2 below). They are non-blocking.

| Item | Value |
|---|---|
| TC PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5126 (author `cubrid-tc-sync-bot`; commits by `hornetmj`, `joonmin83`; reviewers `lht1199`, `vimkim`) |
| base / head / merge-base | `79455ba64871906d730337654bb34f6ef0516091` / `d81e28b0b961da2068cabd8b68ada7db9023b322` / `79455ba64871906d730337654bb34f6ef0516091` |
| Comparison | `git diff 79455ba64871906d730337654bb34f6ef0516091 d81e28b0b961da2068cabd8b68ada7db9023b322` (sha256 `632fa75d…92b33`); 1 added file, `shell/_40_guava/cbrd_28142/cases/cbrd_28142.sh` (+206) |
| Delta since the earlier review | `82dbac26b0..d81e28b0b9` (+85/−24): a new database for the `-C` case, archive 0 removed before vacuum is disabled, subset comparison, a new header |
| Engine revisions used | PR head `5d6b8cc8fb9a547eba365f1ce217b5b4858b1dd6`; fix-free base `af6f1df42bb044376159ab06784526e57cb56647` (the engine PR's base) |
| Snapshot | 2026-11-30 KST |

## Verdict and follow-up

- **Verdict: `no-confirmed-findings`.** Recommendation: **APPROVE**, with the non-blocking comments below.
- **Follow-up review required: no.** All comments are optional. If the author changes the test in response, a short delta review is enough.
- **Merge note.** This TC PR merges together with engine PR #8721 through the author's normal flow. The TC Merge Gate is still open. Engine PR CI (`gha-ci` run 45542944141, 2026-11-25) ran **before** this TC head existed (`d81e28b0b9` was committed 2026-11-26). The release runs in this review are the only release-build runs of this TC head so far. The next engine CI run will cover it.

## What the test does

The test has two independent phases. Each phase uses a fresh database `va28142` with a 20 MB log volume.

1. **`-S` phase.**
   - Setup: `vacuum_disable=yes` from creation. Six "churn" rounds insert and delete 10,000 rows of SHA-2 text (about 10 MB of log each). This leaves archives `0 1 2`.
   - Backup: `backupdb -S -l 0`.
2. **`-C` phase.**
   - Setup, part 1: vacuum is enabled with `log_max_archives=0` and `checkpoint_interval=1min`. The test churns until archive 0 is removed and at least one archive is left. This takes up to 24 rounds, with a 10 s sleep after each.
   - Setup, part 2: `vacuum_disable=yes`, then more churn. The loop ends when `Last_archive_num_for_syscrashes` (from `show log header`) is greater than the oldest archive left.
   - Backup: `backupdb -C -l 0` with the server running.

Each phase then runs the same steps:

- Empty the database directory and run `restoredb`.
- Check that the restored archive set is a superset of the source set. **This is the fail-before oracle.**
- Start the server with vacuum disabled.
- Start the server with vacuum enabled, wait 10 s, and check that the server is alive and that `<db>_latest.err` has no `FATAL`.

**Why the `-C` setup reproduces the defect.** At base, with vacuum disabled, `logpb_backup` asks for the archive of log page 0. Archive 0 is gone in this setup.

- A debug build raises FATAL `-97` and then `assert(false)`.
- A release build falls back to `last_arv_num_for_syscrashes`. The test's setup has pushed that number past the oldest archive, so the backup leaves out archives that are still needed.

The PR head keeps every archive from `last_deleted_arv_num + 1` that is on disk. This mechanism was confirmed in the earlier review.

## Confirmed findings

None.

## Non-blocking comments

- **N1 (header and oracle, carried from T2).** The two `[… enabled]` checks have no fail-before power. Both base runs (debug and release) report `[S enabled] OK`, and the release base also reports `[C enabled] OK`, even though its restored database kept only archive 7 of `3..7`.
  - The header (lines 10–12) says that after the restore, "vacuum then asks for a log page that is not in the restored archives and the server stops". The test does not observe this. The archive checks (cases 2 and 6) are what fail before the fix.
  - Suggestion: state in the header that the archive comparison is the regression oracle, and that the enabled start is a smoke check. Alternatively, make the enabled check observe vacuum actually reading the old blocks; this would need more investigation.
- **N2 (oracle robustness, carried from T3).** `! grep -q "FATAL" $CUBRID/log/server/${dbname}_latest.err` (line 126) passes if the file is missing or unreadable, because `grep` then exits 2. A `[ -r … ]` guard, or treating `grep` exit 2 as NOK, would close this gap.
- **N3 (PR description, stale).** The description still describes the first revision:
  - It says the `-C` backup is taken "from the restored database". It is now a new database.
  - It says the archive lists must be "equal". They are now compared as a subset.
  - Its "How it was checked" table refers to the earlier test (NOK 4 / OK 5, OK 7). The current test has 8 cases.
  - Suggestion: update the description so that later readers of CI history are not misled.
- **N4 (cost, informational).**
  - Measured wall time for one case: head 202 s (release) and 243 s (debug); base 272 s (release) and 289 s (debug).
  - Worst case: both wait loops can run 24 × (churn + 10 s). With the measured churn time of about 4 s, that is roughly 12 minutes in total. This is still below `testcase_timeout_in_secs=1200` in `shell_ci.conf`.
  - Peak disk use is estimated, not measured, at about 0.4 GB. That is a 64 MB data volume, a 20 MB active log, up to 5 × 20 MB archives, and a full backup of the same set.
  - Cleanup is complete: `cleanup` stops the server, runs `deletedb`, and removes the database and backup directories and `*.out`. `finish` restores `cubrid.conf`. Every `stop_here` path runs both.

## Determinism

All four runs followed the same course. Within each build type, the head run and the base run had identical archive lists and loop counts.

| Run | Part 1 rounds until archive 0 removed | Archives left at `-C` backup |
|---|---|---|
| Debug | 7 | `2..6` |
| Release | 7 | `3..7` |

- Part 2 ends once a periodic checkpoint (1 min interval) passes the oldest archive. The 24-round limit leaves about 4× margin over the observed need.
- The loops wait on observed state rather than fixed sleeps. A slow host lengthens the run but should not flip the verdict.
- A setup that never converges ends in a labeled setup NOK (`removed0.out` / `setup_c.out`), never in a false OK.
- No flake was observed. Four runs (two per build type) cannot rule out a rare one.

## Verification actually run

All runs used the native `cubrid-testkit` shell runner, contained (`TESTKIT_CONTAIN=1`, `scenario_disk=on`, one slot, no retry). Each run used TC `d81e28b0b9` read-only and a disposable copy of the install. The runner verdict was checked with `testkit-focused.py verify`.

| Run | Engine | Build | Result | Case results |
|---|---|---|---|---|
| head1 | `5d6b8cc8fb` | debug_gcc | **PASS** (verify 0) | 8/8 OK |
| base1 | `af6f1df42b` | debug_gcc | **FAIL as expected** (verify 1) | 2 NOK: `[S archives]` (`0 1 2` → none); setup C OK, then `backupdb -C` FATAL `unable to find log page 0`, so case 6 NOK and the test stops |
| relhead1 | `5d6b8cc8fb` | release_gcc | **PASS** (verify 0) | 8/8 OK |
| relbase1 | `af6f1df42b` | release_gcc | **FAIL as expected** (verify 1) | 2 NOK: `[S archives]` (`0 1 2` → none); `[C archives]` (`3 4 5 6 7` → `7`). Cases 7 and 8 OK (see N1) |

- Builds: `just configure-build-and-install` / `just build-and-install` for each engine revision and preset. All exited 0.
- Two attempts failed before running any test, because the worktree environment was not initialized. They are retained locally as `*-preflightfail` and do not count as test results.

**Not run:**
- No independent second reviewer.
- No HA or Windows run.
- No run with a deliberately removed `<db>_latest.err`; N2 is a source argument only.

## Coverage

| Area | Owner | Result |
|---|---|---|
| Shell logic: helpers, loops, `set --` use, subset check, `syscrashes` parsing (verified against `show_meta.c` column `Last_archive_num_for_syscrashes`) | coordinator | clean |
| Fail-before and pass-after, debug and release | coordinator (4 contained runs) | confirmed |
| Cleanup, configuration restore, timeout, disk, determinism | coordinator; `init.sh` (`change_db_parameter`, `write_nok`, `finish`) read in CTP `3c2e99197967` | clean; N2, N4 |
| Header and PR text against behaviour | coordinator | N1, N3 |
| Engine change | earlier review [pr8721-review.md](pr8721-review.md) | out of scope here (engine head unchanged, `5d6b8cc8fb`) |

## Budget

- Mode: bounded (default). No hard cap was enforced.
- Agents: none. The coordinator reviewed the single-file shell change directly, because the engine side had already been reviewed by three agents at the same engine head.
- Wall time was about 1.5 h, mostly builds and four test runs of 3–5 minutes each. Token usage was not measured.

## Evidence retention

The run directory is `~/tk/r5126` on the reviewer's host. It holds:

- Per-attempt preflight output, configuration, expected list, `run.log`, `exit.status`, and `verify.txt`.
- The CTP `test_local.log` with the full shell trace.
- The build logs.

The testcase lives in a private repository, so this report describes its behaviour without reproducing its source.
