# Code review: CUBRID/cubrid-testcases-private-ex#5496 at `a1f99e0`

[CUBRID/cubrid-testcases-private-ex#5496](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5496) is the bot-opened TC PR for engine PR [CUBRID/cubrid#8986](https://github.com/CUBRID/cubrid/pull/8986) (CBRD-28535); `hornetmj` wrote the TC commit. It was reviewed on 2026-12-10 (KST) with `cubrid-code-review`, together with the engine PR. Engine report: [../code-review-pr8986-b5ba386/report.md](../code-review-pr8986-b5ba386/report.md). Coverage table: [../code-review-pr8986-b5ba386/coverage.md](../code-review-pr8986-b5ba386/coverage.md).

**Result: no confirmed findings.** The new shell TC reaches the fixed path in SA (`-S`) and client/server (`-C`) mode. Its expected counts follow from the engine loop: one reason line per failed next-volume creation. It passes on a debug build of engine head `b5ba386`. What remains are non-blocking suggestions and one pre-merge process item: retitle the PR.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | 0 (P0 0 / P1 0 / P2 0 / P3 0) |
| Non-blocking notes | T1–T5 below |
| Follow-up review required | **no** |
| Formal GitHub review | `APPROVE` |

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid-testcases-private-ex`, PR #5496, `develop` ← `tc/pr-8986` |
| Base | `3b7d9d2075b008e37e34a3e0684921d0307afdeb` (also the merge base) |
| Head | `a1f99e0df4295c5380f97432073e9f56053b654f` |
| Comparison | `git diff 3b7d9d2075b008e37e34a3e0684921d0307afdeb a1f99e0df4295c5380f97432073e9f56053b654f` |
| Patch | sha256 `fd9fd8dd992adfb2457b2eadcafeb4f4f942f2502f6167fc16f2ba8689a94881` |
| Changed paths | new `shell/_06_issues/_26_2h/cbrd_28535/cases/cbrd_28535.sh` (+59, mode 100755) |

I rechecked the live base and head SHAs before publishing. They had not moved.

## What the TC checks, and why the counts are right

1. The TC creates a database with 20M volumes and sets `backup_volume_max_size_bytes=2M`. The active log is always backed up whole (`log_page_buffer.c:8934`, `last_page = -1`), so the backup always needs a second volume.
2. It creates a directory named `<db>_bk0v001` in the backup destination. When the first volume reaches the size limit, the caller passes `is_new_user = false`. `fileio_get_next_backup_volume` therefore tries to create `..._bk0v001` once, fails, and, with the fix, prints `Unable to mount disk volume ...` one time. On the next loop pass it asks `Backup destination is full ...` through `fileio_find_restore_volume`.
3. Answer `0` quits. Answer `1` retries the same name, which fails again and prints a second reason line. So the counts are:

| Case | Answers | Prompts (precondition) | Reason lines, head | Reason lines, base |
|---|---|---|---|---|
| SA `-S` | `0` | 1 | 1 | 0 |
| CS `-C` | `1`, `0` | 2 | 2 | 0 |

Points checked:
- The prompt count proves that the 2M setting took effect and that the failure path was reached.
- A failure in an earlier step ends as a precondition NOK. It cannot produce a false OK.
- The only emitter of the reason on the `backupdb` path is the changed site. A first-volume failure does not print it.
- DISPLAY_ONLY prompts read no stdin, so the piped answers are consumed only by the real prompts. On EOF both SA and CS return QUIT, so a regression gives a NOK, never a hang.
- `SKIP_CHECK_FATAL_ERROR=TRUE` is justified, because quitting sets `ER_LOG_CANNOT_ACCESS_BACKUP` with fatal severity (`file_io_backup.c:4804`). The next TC's `init` clears `$CUBRID/log`.
- `finish` restores `cubrid.conf`. The cleanup order is: stop the server, run `cubrid deletedb`, remove the work files, then call `finish`.
- The block is a directory, not a permission change, so the TC behaves the same for root and non-root runs.

Rulebook placement: CBRD-28535 is a Correct Error issue written in 2026 H2, so the TC belongs under `shell/_06_issues/_26_2h/`. The path follows `<name>/cases/<name>.sh`.

## Verification

| Check | Configuration | Result |
|---|---|---|
| Focused run of this TC (coordinator) | Engine head `b5ba386` `debug_gcc`. TC head `a1f99e0df429`. CTP develop `3c2e99197967`. Native cubrid-testkit, contained, one case. | `[OK]`; `testkit-focused.py verify --suite shell`: `total=1 success=1 fail=0` |
| `cubrid-tc-rules-check --repo … --branch a1f99e0… --base 3b7d9d2…` | — | exit 0, but the checker skips shell TCs ("rules not implemented for this suite"), so this is no evidence for this TC. The reviewer checked the rulebook by hand against `shell/AGENTS.md` and `shell/rules/*.md`. |
| `bash -n`, `shellcheck` | — | Syntax OK. Shellcheck reports only CTP-idiom warnings (SC2154 `init_path`, SC2164 `cd`) and infos. |
| TC on base `7ccb5bc86` | — | **Not run by the reviewers.** The author reports NOK 2/2 with 0 reason lines. That matches the inverted check that the engine report explains. |

## Non-blocking notes

| ID | Note | Suggested action |
|---|---|---|
| T1 (process, before merge) | The PR title is still the bot default `[CBRD-28535] Draft: TC changes for PR CUBRID/cubrid#8986`. `shell/AGENTS.md` asks for a descriptive title without `Draft: TC changes for PR` before this PR merges, because the squash merge keeps the title. The commit message also has only a subject line. | Retitle before the final merge, for example `[CBRD-28535] Add a TC for the reason shown when the next backup volume cannot be created`. |
| T2 | `shell/rules/test-perspectives.md` suggests a positive control next to each error scenario. The TC has no unblocked multi-volume run showing that `..._bk0v001` is created and no reason line appears. The prompt-count precondition already shows that the check runs, and the author ran the unblocked case by hand (`NOBLOCK=1`). | Optional third verdict: an unblocked `backupdb -S` where `${db}_bk0v001` is a regular file and there are 0 reason lines. |
| T3 | Setup steps (`cubrid_createdb`, `cubrid server start`) are not checked one by one. A failure still ends as a precondition NOK with the log attached, so there is no false pass. Only the cause is less obvious. | Optional: write a named NOK for a setup failure. |
| T4 (style) | The two NOK kinds (precondition and reason count) look alike in the result. The reason grep is not tied to the blocked volume name. `printf "$answers"` triggers SC2059, but it is safe with fixed literals. | Optional: note the cause in the log before `write_nok`, grep for `Unable to mount disk volume ".*${db}_bk0v001"`, and use `printf '%b'`. |
| T5 (environment) | The greps use English catalog text. With a non-English `CUBRID_MSG_LANG` the TC would end as a precondition NOK, never a false OK. I found no rule in the shell rulebook that requires pinning the language, and many shell TCs grep English text the same way. | Optional: `export CUBRID_MSG_LANG=en_US` after `init test`. |

## Budget and coverage

- **Reviewers:** this TC was reviewed by the TC seat (sonnet, xhigh). The same seat answered the engine shared-challenge question independently of the systems seat.
- **Budget:** bounded mode with no hard cap. The TC seat finished within its target.
- **Coverage:** complete. The TC run on base is a disclosed gap; the author's NOK run and the source argument cover it.
