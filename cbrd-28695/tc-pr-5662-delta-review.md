# CUBRID/cubrid-testcases-private-ex#5662 delta review (CBRD-28695)

Goal: re-review the TC change made after vimkim's APPROVE at `aeb7b7f2`, on the author's re-request.

Result: commit `a6124335` addresses the prior notes T1 (createdb rc), T2 (command substitution in `[ ]`), T3 (broad cleanup and stale appended `.sql`) and T5 (NOK message). It does not change what the TC detects. No defect was confirmed.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5662 |
| Engine PR | CUBRID/cubrid#9107 head `c8ace6340e46e4a1de561d2c6f7ca3cfc6b55d8e` (APPROVED) |
| Base | `455686a718283d1b05748d493cc3aaf534e4a8ee` (develop) |
| Head | `a61243357adf139781acd2a9691630fec272cc3d` |
| Merge base | `455686a718283d1b05748d493cc3aaf534e4a8ee` |
| Previously reviewed head | `aeb7b7f25e0bc06811103054643d4636f8d430ed` (APPROVED); [prior report](pr-9107-review.md) |
| Delta | `shell/_06_issues/_26_2h/cbrd_28695/cases/cbrd_28695.sh` +11/-4 |
| Date | 2026-12-14 |

## Verdict

- **Verdict:** `no-confirmed-findings`.
- **Follow-up review required:** no.

## What changed

1. `cleanup` no longer removes `*.log *.sql`. It removes an explicit list of the files the TC creates.
2. `server_runs` and the `cub_server` count put their command substitution into a variable before `[ ]`.
3. The TC captures the `cubrid_createdb` rc and aborts with the tail of `createdb.log` on failure.
4. `rm -f create.sql drop.sql` runs before the generation loop.
5. The NOK message for a server that stopped during the commit now shows the last 3 lines of the server error log.

## Safety facts

| # | Fact | Evidence |
|---|---|---|
| F1 | The createdb check is correct. `cubrid_createdb` returns the status of `cubrid createdb`, and `createdb()` in `util_sa.c` returns `EXIT_FAILURE` on every error path. The rc is captured right after the call. `cd ..` runs before the check. `abort` expands its message before `cleanup` removes the log. | Level 3 |
| F2 | The pre-loop `rm -f` covers exactly the appended files. The script's only `>>` targets are `create.sql` and `drop.sql`. | Level 2; the coordinator replayed `grep -n '>>'` at head (lines 80, 81, 84, 85) |
| F3 | The narrowed cleanup removes every file the TC creates by redirect and nothing else. | Level 2 |
| F4 | No detection line changed. The DROP transaction, the leaf-count premise, `kill -9`, restart, the 0 rows / 0 keys check, checkdb and the 400 recreates are untouched. The prior detection matrix against engine #9107 still holds. | Level 3 |
| F5 | The changed lines follow the shell writing rules. `bash -n` and `sh -n` return 0. | Level 2 |

The coordinator also replayed the full `+`/`-` line set of the delta.

## Confirmed findings

None.

## Non-blocking observations

- **O1 (cosmetic).** CTP `write_nok` echoes its message unquoted, so a `***` in the error-log tail may glob-expand in the NOK text. The verdict is not affected.
- **O2 (style).** `[ $createdb_rc -eq 0 ]` and `[ "$srv_count" -eq 1 ]` have no default value. Both values are always numeric.

## Limitations

- The TC was not executed, because local builds are forbidden for this review.
- CI was not re-collected for `a6124335`. The previous pass was for `aeb7b7f2`.

## Coverage and budget

- One reviewer: Claude Sonnet, TC role, about 29 tool calls, about 4.3 minutes. Its report: [tc-pr-5662-delta-review-reviewer.md](tc-pr-5662-delta-review-reviewer.md).
- Bounded mode, no hard cap.
