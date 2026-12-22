# Execution evidence: CUBRID/cubrid-testcases-private-ex#6031 (CBRD-29180 shell TC)

This document adds test runs to [pr-6031-tc-code-review.md](pr-6031-tc-code-review.md). That review was source-only and left the live runs open (`TC-U01`, `TC-U02`). A second review of the same snapshot, done in parallel, ran the TC. It did not post a second GitHub comment or review.

- **TC head:** `103554d08fba1488c0380bfea9a163534db4b04f` (script blob `c2338412d8`), base `7a4d14bab017d068b5cc8a2b6c61b118594a95f4`
- **Engine with the fix:** `a8c982e8778d2324f749b9cf9f4440ea2761ccec` (PR [#9392](https://github.com/CUBRID/cubrid/pull/9392) head)
- **Engine without the fix:** `aa1a13a1f77d7a3a7b5740cd9060ff0ddcade8f2` (merge base of #9392)
- **Date:** 2026-12-22 (Asia/Seoul)

## Result

- **The TC detects the bug on release and debug builds.** The unmodified TC failed at `cbrd_29180-4` in 3 of 3 runs without the fix. PR #6031 reports this only for release. `test_shell` in the engine PR CI runs a debug build, so the debug result is the one that matters there.
- **The TC passes 7/7 with the fix** in 3 of 3 runs (1 release, 2 debug).
- **No run showed a false failure or a false pass of the unmodified TC.** The sample is small and comes from one host.

## Runs of the unmodified TC

Native `cubrid-testkit` shell runner, contained slot, `scenario_disk=on`, 8 CPUs per run.

| Engine | Build | Result | Time | Other runs at the same time |
|---|---|---|---|---|
| with fix | debug | OK 7/7 | 186 s | none |
| with fix | debug | OK 7/7 | 472 s | up to 8 |
| with fix | release | OK 7/7 | 494 s | up to 8 |
| without fix | release | NOK at verdict 4 | 45 s | up to 8 |
| without fix | debug | NOK at verdict 4 | 65 s | up to 8 |
| without fix | debug | NOK at verdict 4 | 63 s | up to 8 |

Each NOK carried `Unable to mount disk volume ".../db29180_lgat"`.

## Per-round behavior without the fix

A scratch copy of the TC went on after a failed round and logged each round. It ran once on release and twice on debug.

| Scenario | Rounds that failed on the volume lock |
|---|---|
| `csql -S` right after the kill | 9 of 9 |
| `cubrid server start` after killing server and master | 12 of 12 |

- `holds_lock` was true in 21 of 21 rounds.
- The killed server kept the `_lgat` lock for 300 to 1182 ms (median 414 ms) after `kill -9`. PR #6031 reports 150 to 250 ms. These runs shared the host with others, so an idle host may release the lock sooner.

## What this means for the published findings

| ID | Published | Evidence from this run |
|---|---|---|
| `TC-01` | P1 | **The coverage gap is real, but part of the stated impact does not hold.** The TC does pass 7/7 on `a8c982e877`, which has engine defect `F-01`, so it does not guard against lockless or double mounts. Two points weigh against P1. (1) By source, if `fileio_is_exiting_process()` always returned true, a mount against a live holder would still be refused with `ER_IO_MOUNT_LOCKED` after the 60 s cap (`FILEIO_MAX_WAIT_EXITING_HOLDER_MSECS`). It would be slow, not unlocked. (2) `shell/_06_issues/_11_1h/bug_bts_3680_2` already checks that `checkdb -S` is refused while the server is alive. A concurrent-mount check is still a useful addition once #9392 fixes `F-01`. |
| `TC-02` | P2 | **The weakness is real by source; no false pass was seen.** The lock is sampled before the mount starts, and both scenarios share one counter. In practice all 21 rounds without the fix hit the lock. |
| `TC-03` | P2 | **Not reproduced.** The three aborted runs cleaned up and ended in 45 to 65 s. They aborted after `stop_load`, so they do not test a hung server. |
| `TC-04` | P2 | **Related gap confirmed.** With the load SQL pointed at a table that does not exist, the TC still passed 7/7 (debug, with fix). Nothing in the TC shows that the load worked. A check for rows with `a > 100000` and for the values of `b` closes this. The lock check itself does not depend on the load. |
| `TC-U01` | unverified | **Run time cleared on this host.** 186 s alone and at most 494 s under heavy disk sharing, against the 1200 s limit. Peak disk use on the CI pod's tmpfs was not measured. |
| `TC-U02` | unverified | **Not seen.** No round lost the lock before the sample. |

On this evidence, the parallel review found no confirmed P0 to P2 defect in the TC. It rated the overlap verdict and the unchecked load as P3 improvements. The formal review on the PR remains `CHANGES_REQUESTED`. Whether to keep it is the reviewer's decision.

## Limits

- No run in the real CI pod (root, tmpfs, `cubridci` image). The PR had no `test_shell` run at review time.
- The local CTP checkout (`3c2e991`) was 22 commits behind `origin/develop`.
- The release builds used `-Wno-error=return-local-addr`, because GCC 11.5 stops on a warning in `object_domain.c` at both engine revisions. This is unrelated to either PR.
- The engine PR will change (`F-01` to `F-03`). Run the TC again on its next head.
