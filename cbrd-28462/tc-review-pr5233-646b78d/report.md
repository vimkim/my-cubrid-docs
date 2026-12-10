# TC delta review: CUBRID/cubrid-testcases-private-ex#5233 at 646b78d213

This review rechecks the TC PR [CUBRID/cubrid-testcases-private-ex#5233](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5233). The PR is the companion TC of engine PR [CUBRID/cubrid#8805](https://github.com/CUBRID/cubrid/pull/8805), which is already approved at `fa0cdaa520`. It covers what changed since the earlier light review at `c10bfdfd40` ([tc-5233-review.md](../code-review-pr8805-fa0cdaa/tc-5233-review.md)).

**Result: `no-confirmed-findings`. Follow-up review required: no.** The delta changes one check, and that change fixes optional nit 1 of the earlier review. A coordinator replay in csql proved the nit was a real false pass, and showed that the new check accepts only the `count(*)` result line and rejects a failed SELECT.

## Identity

| Item | Value |
| --- | --- |
| Repository | `CUBRID/cubrid-testcases-private-ex`, PR #5233 (`tc/pr-8805` → `develop`, author `app/cubrid-tc-sync-bot`; the commits are by joonmin83 (hornetmj)) |
| Base | `6e7744d4a7a9c3ceee918b0833490563b6c7f50c` (equal to the merge base) |
| Head | `646b78d213cb8fbc9069b4303fd5d9142ac633a2` |
| Earlier reviewed head | `c10bfdfd40564f6cc76b90f0a12c142546e51833` (review COMMENTED, 2026-12-02) |
| Full comparison | `git diff 6e7744d4a7a9c3ceee918b0833490563b6c7f50c 646b78d213cb8fbc9069b4303fd5d9142ac633a2`: 1 file, +78/-0, patch SHA-256 `7813c571…1ee50` |
| Delta comparison | `git diff c10bfdfd40564f6cc76b90f0a12c142546e51833 646b78d213cb8fbc9069b4303fd5d9142ac633a2`: 1 file, +2/-1, patch SHA-256 `73f49f49…a1a3f` |
| Snapshot | 2026-12-10 (KST). The base and head were rechecked against the live PR before publication. |

## What changed

There is one commit in the delta: `646b78d213 [CBRD-28462] Match the count(*) result line alone, not the update's rows-affected line`. It changes check 3 of [`shell/_40_guava/cbrd_28462/cases/cbrd_28462.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/646b78d213cb8fbc9069b4303fd5d9142ac633a2/shell/_40_guava/cbrd_28462/cases/cbrd_28462.sh#L58-L64):

```diff
-if [ `grep -c "60000" csql.log` -ge 1 ]; then
+# the count(*) result line alone, not "60000 rows affected." of the update; and no error
+if [ `grep -c "^ *60000$" csql.log` -eq 1 ] && [ `grep -c "ERROR" csql.log` -eq 0 ]; then
```

The rest of the file, including checks 1, 2 and 4, is the same as at `c10bfdfd40`, which the earlier review covered. The number of verdicts stays at four (`cbrd_28462-1`..`-4`).

## Verification

### Source fact: the UPDATE line contains 60000

In csql, `src/executables/csql.c` (develop) formats an INSERT, UPDATE, DELETE or MERGE result with `snprintf (stmt_msg, …, msg_p, db_error, "affected")`, where `msg_p` is `CSQL_ROWS` ("%d rows %s."). The UPDATE of check 3 changes 60000 rows, so csql.log holds the line `60000 rows affected. …`. The old `grep -c "60000"` matched that line too.

### Coordinator replay in csql

This replay ran the SQL of check 3 unchanged on a scratch database in SA mode (`csql -S`, release build of a recent develop install, default 16K page; the page size does not affect the csql output format). The database was then deleted.

Positive run, the TC's own SQL (`cat -A` shows no trailing spaces on the result line):

```
120000 rows affected. (0.830920 sec) Committed. (0.095241 sec) $
60000 rows affected. (0.346278 sec) Committed. (0.038141 sec) $
=== <Result of SELECT Command in Line 6> ===$
              count(*)$
======================$
                 60000$
1 row selected. (0.034844 sec) Committed. (0.000025 sec) $
```

| Pattern | Matches |
| --- | --- |
| old `grep -c "60000"` | 2 (UPDATE line and result line) |
| new `grep -c "^ *60000$"` | 1 (result line only) |
| new `grep -c "ERROR"` | 0 |

New verdict: OK, which is the expected result.

Negative run, with the UPDATE succeeding and the SELECT failing (`select count(*) from no_such_table`):

```
60000 rows affected. (0.377080 sec) Committed. (0.053490 sec)
In line 3, column 1,
ERROR: before ' ; '
Unknown class "dba.no_such_table".
```

| Pattern | Matches | Verdict |
| --- | --- | --- |
| old `grep -c "60000"` -ge 1 | 1 | **OK: false pass** |
| new `grep -c "^ *60000$"` -eq 1 | 0 | NOK |
| new `grep -c "ERROR"` -eq 0 | 1 | NOK |

The new check is exact in both directions. csql in batch mode does not echo the query text, so the unanchored `ERROR` pattern can match only real error output. A broader negative pattern can cause only a false NOK, never a false OK.

The `count(*)` of 84 `db_class` rows in this install is also above the 50 rows that the INSERT needs (50³ ≥ 120000). That concern was optional nit 2 of the earlier review.

### Author's run

The author reports that the TC passed 4 OK (`cbrd_28462-1`..`-4`) on a debug build of engine head `fa0cdaa52` after this change, in the [reply to the earlier inline comment](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5233#discussion_r4769005638). This review did not run the full shell TC again; the replay above covers the changed check.

### Rulebook

`cubrid-tc-rules-check --repo <tc worktree> --branch HEAD --base 6e7744d4a7` printed PASS with 0 errors, but it skips shell TCs ("rules not implemented for this suite"). A manual check against `shell/rules/writing-rules.md` gave these results:

- "Write a grep that gives a verdict so it matches only the line it checks" (anchors): now met. The old pattern broke this rule.
- "Compare a count with `-eq`": now met (`-eq 1` replaces `-ge 1`).
- "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable": not met by the changed line, nor by unchanged lines 40-41. The rule exists because a bad value can send a TC down its OK branch. Here `grep -c` always prints one integer for an existing file, and an empty value would make `[` fail, which leads to `write_nok`. There is therefore no false OK. This is a style note only and does not block (minor note M1).

## Findings

- Confirmed defects: none (P0 0, P1 0, P2 0, P3 0).
- Minor note M1 (does not block): line 59 uses backticks without quotes inside `[ ]`, as lines 40-41 already did. To follow the rulebook, the form would be `cnt=$(grep -c '^ *60000$' csql.log)` and then `[ "${cnt:-0}" -eq 1 ]`. As explained above, it has no effect on the verdict.
- Earlier nits: nit 1 (the loose `60000` grep) is fixed by this delta. Nit 2 (the INSERT depends on the size of `db_class`) and nit 3 (on base, a release build may not fail deterministically) were optional and still apply. Neither one blocks.

## Coverage

| Path / invariant | Owner | Evidence | Result |
| --- | --- | --- | --- |
| `cbrd_28462.sh` L58-L64: check 3 OKs only when the SELECT returns 60000 and nothing failed | coordinator | csql source, replay with the positive and negative SQL | OK |
| `cbrd_28462.sh` other lines (checks 1, 2, 4, setup, cleanup) | coordinator | unchanged since `c10bfdfd40`; earlier review | covered earlier |
| Verdict count is still 4 | coordinator | diff; the author's 4 OK run | OK |
| Shell rulebook conformance of the changed lines | coordinator | manual read of `shell/rules/writing-rules.md` | OK, minor note M1 |
| Engine behavior (DWB log2) | n/a | engine PR #8805 approved at `fa0cdaa520`, see [report.md](../code-review-pr8805-fa0cdaa/report.md) | out of scope |

Engine reviewer roles (systems, concurrency, storage, recovery, HA) do not apply: the delta changes only one shell grep. No independent second check was run, because the claim is narrow and the replay settles it directly.

## Limits

- The full shell TC was not run again in this review. The replay ran in SA mode with a 16K page, not in server mode with a 4K page. The csql result format does not depend on either setting.
- The PR is a TC-only change. CI state and the TC Merge Gate are not part of this verdict.

## Budget

Mode: bounded by default. There was no explicit limit and no hard cap. No reviewer agents were launched; the coordinator did the whole review, because the scope is a 3-line delta in one TC. Usage was not measured.

## Merge handling

The TC PR stays open until the final `/cubrid-pr-merge` handoff of engine PR #8805. This review does not merge or close it.
