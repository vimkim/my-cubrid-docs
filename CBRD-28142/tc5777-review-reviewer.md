# Reviewer report: private-ex#5777

## Pinned identity
- Repo/PR: CUBRID/cubrid-testcases-private-ex#5777 (hornetmj), "[CBRD-28142] Revise cbrd_28142 to follow the shell writing rules"
- Base / merge-base: b5658520dcbb0bceba61d2b034432a41b043c96f
- Head: f4a8b80e307c507c6becd1b46053cbd4795f13cf (`refs/review-tmp/5777`). Two commits: c015f5c65f (the rules rewrite) and f4a8b80e30 (`< /dev/null`).
- Change: 1 file, renamed with edits (R063): `shell/_40_guava/cbrd_28142/cases/cbrd_28142.sh` -> `shell/_06_issues/_26_2h/cbrd_28142/cases/cbrd_28142.sh`. The old directory held only this script, with no answer files.
- Related history: TC added in 332465eaab (#5126, 2026-12-01). Engine fix ac6996ddef (CUBRID/cubrid#8721).

## Inspected paths and commands
- Run dir: manifest.md, files.txt, diff.patch.
- `git show <head>:shell/_06_issues/_26_2h/cbrd_28142/cases/cbrd_28142.sh` (full file) and the base file. `git ls-tree` on both paths.
- Rules at base: `shell/rules/writing-rules.md` (full), `shell/AGENTS.md` (commit-message rule, CI pod timeout of 1200 s, tmpfs).
- CTP `cubrid-testtools` origin/develop (2306858, 2026-12-10):
  - `CTP/shell/init_path/init.sh`: `wait_until` (l.134), `cubrid_createdb` (l.1674), `CUBRID_CHARSET` default `en_US` (l.45-47).
  - `CTP/shell/init_path/cubrid`: the deletedb/server wrapper.
- `gh pr view 5777` and `gh pr view 5126` (bodies, read-only).
- `git log --all --grep CBRD-28142`, and a `git grep` for references to the old path. Only the new path exists, and no list or config file refers to the TC.
- Scratch evidence in `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-my-cubrid/fdb1a758-30f7-47e7-9cd3-ffb5086abb1b/scratchpad/r5777/`:
  - `head.sh`, `base.sh`: extracted scripts.
  - `bash -n head.sh` -> 0 and `sh -n head.sh` -> 0.
  - `shellcheck.txt`: only intentional or pre-existing warnings (SC2046 on the deliberate `set -- $(archives)`, SC2164 `cd`, SC2115 `rm -rf $dbname/*`). Nothing new of substance.
  - `probe.sh` + `probe.out`: the real CTP `wait_until` (copied from origin/develop) driving the PR's two condition functions with stubbed churn/archives/syscrashes under `sh` (bash POSIX mode). Output:
    - `removed0 rc=0 churns=3 outer=$1=outer1 $#=2`: the condition becomes true and the caller's positional parameters are not clobbered.
    - `passed(empty syscrashes) rc=1 churns=19`: an empty `syscrashes` makes the condition false with no stderr, and the wait times out with rc 1.
    - `passed(sc=3) rc=0 churns=2`.
  - `verdicts.txt` check: the `write_ok`/`write_nok`/`stop_here` lines differ between base and head only by the added `< /dev/null` and the `cubrid_createdb` change.

## Change summary
1. Header comment turned into a `:<<'DESCRIPTION'` block on line 2 with `Issue: CBRD-28142` and `Test: …`. Text is unchanged.
2. TC moved from `_40_guava` to `_06_issues/_26_2h` (Correct Error; TC written 2026-12).
3. `cubrid createdb … en_US.utf8` replaced with `cubrid_createdb …`, which appends `$CUBRID_CHARSET` (default `en_US`).
4. The two `for i in $(seq 1 24); do churn; check && break; sleep 10; done` loops replaced with `wait_until -i 5 300 churn_until_removed0` and `wait_until -i 5 300 churn_until_passed`. Each new function runs one churn and then the same check as before. The existing post-checks still call `stop_here` on a timeout.
5. A comment justifies the remaining `sleep 10` after vacuum is enabled.
6. `< /dev/null` added to backupdb -C/-S, restoredb, and deletedb.
7. A comment explains why the data volume is 64M.

## Safety facts (with evidence level)
- **S1. Same scenario and verdicts (level 3).** Every verdict and abort line is byte-identical apart from the stdin redirect and the createdb helper (`verdicts.txt`). Same 8 verdicts: setup, S×3, setup C, C×3. Same setup preconditions: archive 0 removed; checkpoint past the oldest archive. The regression power does not change:
  - Per #5126, the -S path fails deterministically before the fix (archive code was SERVER_MODE-only): "NOK 4 / OK 5" on b79bb0d33.
  - The -C path was only a timing-dependent guard from the start, as the description block already says. This PR does not change that.
- **S2. Wait semantics preserved (level 3, plus a stub probe of the CTP helper at level 4 for the shell mechanics).**
  - Both versions churn first, then test, then pause. Old bound: 24 iterations with a 10 s pause. New bound: 300 s with a 5 s pause.
  - On a timeout, both versions fall through to the same post-check, which calls `stop_here`. That is `write_nok`, `cleanup`, `finish`, `exit 1`.
  - The condition runs in the current shell, so a churn failure still exits through `stop_here`, as before.
  - Positional parameters set inside the function are local to it (probe confirmed).
- **S3. No new false OK (level 3).**
  - New code `[ "$(syscrashes)" -gt "$1" ] 2>/dev/null`: an empty or invalid value makes `[` fail, so the wait keeps going and the post-check `! [ … ]` takes the NOK path. The failure direction is safe (probe confirmed).
  - The grep and exit-code captures are unchanged.
- **S4. `cubrid_createdb` is equivalent (level 2).**
  - It runs `cubrid createdb $* $CUBRID_CHARSET` as its last command, so its exit status still feeds `|| stop_here`.
  - The charset changes from en_US.utf8 to en_US (ISO-8859-1). The inserted values are ASCII hex from `sha2`, 1024 chars, which fits `varchar(2000)` in either charset, so the log and data volume are the same, as the PR states.
- **S5. `< /dev/null` is harmless (level 2).** The CTP `cubrid` wrapper passes stdin through for these utilities, and deletedb's `do_check_more_errors` is unaffected. A prompt would now hit EOF and fail into `stop_here` (a NOK) instead of hanging until the TC timeout. That is an improvement.
- **S6. Run time stays within budget (level 3, estimated).**
  - CI pod TC timeout is 1200 s. Measured normal run: 253 s.
  - Worst case: wait 1 succeeds near 300 s and wait 2 times out at 300 s, about 730 s in total. A wait-1 timeout aborts before wait 2. Old worst case was 24×(churn+10 s) per loop, about the same.
- **S7. Cleanup unchanged and complete (level 2).** It removes `$dbname` and `$bkdir` and runs `rm -f *.out`. This covers every new file name: `../createdb.out` lands in `cases/`, plus `removed0.out` and `setup_c.out`. The PR creates no new files or directories.
- **S8. Placement (level 2/1).**
  - `_06_issues/_26_2h` matches the rule: Correct Error, TC written in 2026 H2.
  - The issue type is taken from the PR body only. I did not check Jira.
  - No release-branch copy of the TC exists in the local refs (`git branch -r --contains 332465eaab` is empty), so the move causes no backport path divergence.

## Candidate findings
None at P0–P2.

- **R5777-1. P3 (rule nonconformance, no functional defect). Status: proposed nit, non-blocking.**
  - Location: `shell/_06_issues/_26_2h/cbrd_28142/cases/cbrd_28142.sh` l.99, the new `churn_until_passed`, `[ "$(syscrashes)" -gt "$1" ] 2>/dev/null`. The same pattern was already at l.213.
  - Rule: writing-rules.md l.60, "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable with a default value". Rule l.167 asks a changed TC to come in line with the New TC rules.
  - The PR claims rules conformance, and this line is newly written code.
  - Impact: none on verdicts. The error path makes the test false, which only leads to waiting or NOK (probe-verified). The `2>/dev/null` hides the cause in a NOK, but `setup_c.out` still records the `syscrashes` value.
  - Suggested fix: `sc=$(syscrashes); [ $# -ge 2 ] && [ "${sc:--1}" -gt "$1" ]`, and the same at l.213.
  - Evidence: level 3 plus a stub probe (`probe.out`). Coordinator replay: not needed.

## Cleared risks / rejected hypotheses
- A function as the `wait_until` condition instead of `eval '…'`: the function is re-run on each try, which meets the purpose of rule l.107.
- The 5 s interval is shorter than the old 10 s. That means more churns per unit of time, which only speeds the archive and checkpoint progress the conditions wait for. Worst-case churn count in the vacuum-disabled phase is about 30 vs 24 before: roughly 25% more tmpfs use, and only on the timeout path. Acceptable.
- The return code of `wait_until` is ignored, but the explicit post-checks with `stop_here` cover it.
- `sleep 10` kept: rule l.109 allows a fixed sleep when the passing of time is the condition and a comment says why. Both hold. The line is unchanged from base.
- Description block: line 1 is `#!/bin/bash`, line 2 is the quoted `:<<'DESCRIPTION'` with the issue key, and `. $init_path/init.sh` and `init test` follow it. This matches rules l.41-50.
- The abort path, `write_nok <file>` messages, the localhost rule (no address used), and the commit message prefix "Revise testcase for …" all conform or are untouched.
- No answer or expected files exist, so there is nothing to keep consistent.

## Unresolved questions (non-blocking)
- The CBRD-28142 Jira issue type (Correct Error) was not checked against Jira; it comes from the PR body.
- Optional: whether vacuum progress after re-enabling could be polled instead of the `sleep 10`, for example with `cubrid vacuumdb --dump`. This is pre-existing behaviour, allowed by the rule, and outside this PR's scope.

## Recommended verdict
**APPROVE**, optionally with the P3 nit R5777-1 as a non-blocking comment.
- The rewrite preserves behaviour: same scenario, same 8 verdicts, same setup preconditions, same NOK and abort paths.
- No new false OK or NOK was found.
- No material unverified risk blocks approval. Execution evidence comes from the author's 4 runs on debug build 9e89f9699 (8 OK each) in the PR body; this review did not run the TC.

## Budget status
Complete, within about 20 minutes. Coverage is complete for the assigned checks (1)–(4). Evidence: level 2–3 from source, plus a level-4 stub probe of the CTP `wait_until` mechanics. No TC or CUBRID execution, per instructions.
