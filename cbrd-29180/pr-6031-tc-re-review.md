# Re-review — CUBRID/cubrid-testcases-private-ex#6031 (CBRD-29180 shell TC) at `4a1d4b5081`

- **Pull request:** [#6031](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6031), branch `tc/pr-9392`, author `beyondykk9`
- **Goal:** check the changes and answers given for the [first review](pr-6031-tc-code-review.md) of `103554d08f`, with runs.
- **Snapshot:** base and merge base `7a4d14bab017d068b5cc8a2b6c61b118594a95f4`, head `4a1d4b50818b6554917c186953c1d1e85b278018`, patch SHA-256 `c397b9be355d692887c6fa2696ea81c3deaa78779510f10119ffed414f7ae70f`
- **Engine:** [CUBRID/cubrid#9392](https://github.com/CUBRID/cubrid/pull/9392) at `e301e8202f` ([re-review](pr-9392-re-review.md)), `debug_gcc` build
- **Changed file:** [`cbrd_29180.sh`](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/4a1d4b50818b6554917c186953c1d1e85b278018/shell/_06_issues/_26_2h/cbrd_29180/cases/cbrd_29180.sh) (+392)
- **Date:** 2026-12-22 (Asia/Seoul)

## Verdict

- **Verdict:** `no-confirmed-findings` for blocking defects (P0/P1/P2: 0). Three non-blocking P3 items were confirmed.
- **Follow-up review required:** `no`.

The TC passes on the fixed engine and fails on each of the four broken engines it was run against.

## Runs

Native `cubrid-testkit` shell runner, contained slot, `scenario_disk=on`, root inside the container, 80-CPU host. All eight runs ran at the same time. The broken engines are the head build with only `file_io.c` replaced or changed in `libcubrid.so` and `libcubridsa.so`.

| Engine or TC variant | Result | NOK verdicts | Time |
|---|---|---|---|
| Fixed engine, 3 runs | OK 12/12 each | none | 201, 213, 206 s |
| Merge base, without the fix | NOK | 5, 7, 9 (refused, naming the killed pid) | 195 s |
| First PR version `a8c982e877` | NOK | 7 (`user ??? on process 0` in 2 of 2 rounds) | 203 s |
| Every holder treated as exiting | NOK | 4 (still waiting after 30 s), 7 | 238 s |
| Mount goes on without the lock | NOK | 7 (both `csql -S` mounted), 9 (server holds no lock) | 156 s |
| Fixed engine, load SQL broken on purpose | OK 12/12 | none, see TC-06 | 178 s |

Verdict 7 on `a8c982e877` caught the empty lockby file (engine `F-03`), not the double mount (`F-01`). This agrees with the author's statement that the TC does not reproduce the `F-01` race.

## Status of the first review's items

| ID | Result |
|---|---|
| TC-01 (P1) live control, concurrent mount, lock after start | **Resolved.** Verdicts 4, 7 and 9 each failed on a matching broken engine |
| TC-02 (P2) overlap evidence | **Resolved.** The lock is sampled after the mount starts, per section, with a reason comment. All six runs that finished section 5 reached 3/3, 2/2 and 4/4 rounds |
| TC-03 (P2) load and cleanup | **Resolved.** The load is told to stop right after the kill, and cleanup stops the server before a bounded wait |
| TC-04 (P2) recovered values and `.err` files | **Resolved.** The check reads column `b`, `checkdb` is a verdict, and new `.err` files are read after every failed start |
| TC-05 (P3) quoting | **Resolved** |
| TC-U01 run time and table growth | **Resolved.** 156 to 238 s against the 1200 s limit. The load deletes the rows it adds |
| TC-U02 overlap flake | **Not seen**, but not measured in the CI pod, see below |

## Non-blocking findings

### [TC-06] P3 — the TC passes when the load never works

- **Where:** `start_load ()` and `rows_sql`. The load output is discarded, and the row check accepts the setup value `x` as well as `y`.
- **Evidence:** with the load pointed at a table that does not exist, the TC was OK 12/12. The first version had the [same gap](pr-6031-tc-execution-evidence.md), but the GitHub comments on this PR did not mention it.
- **Impact:** low. The current load SQL works (14286 of 100000 rows became `y` in a separate run), and the lock wait is tested without a load. If the load broke later, recovery would be tested with almost no work, and nobody would see it.
- **Fix direction:** in section 6, also require at least one row with `b = repeat('y', 180)`.

### [TC-07] P3 — cleanup leaves `csql.err` and `csql.access`

- **Where:** the `rm -f` line in `cleanup ()`. The shell writing rules ask a TC to remove the files it created.
- **Evidence:** `csql` left both files in its working directory in a separate run. The run directories of the TC itself were already gone.
- **Fix direction:** add `csql.err* csql.access*` to the `rm -f` line.

### [TC-08] P3 — an abort in section 5 hides the first failure

- **Where:** `start_server restart$i.log || abort restart$i.log` in section 5.
- **Evidence:** on the engine without the lock, the reason (`no cub_server ... holds the lock`) was in `start_fail.log`. The TC printed only `restart1.log`, which says that the server is already running.
- **Fix direction:** append the restart log to `start_fail.log` and abort with that file.

## Unverified, not blocking

- **Verdict 10 in the CI pod.** A new `cub_server` must run before the killed one lets the lock go. Here every finished run reached 4 of 4 rounds. The author reports 2 to 4 of 4. The killed server held the lock for 0.13 to 0.49 s in these runs. If the CI pod frees the memory much faster, the verdict could be NOK on a correct engine. One `test_shell` run on the engine PR settles this.
- **Verdicts 6 and 8 by source.** They show that the lock was held after `csql -S` was started, not that `csql -S` had reached the lock. The merge-base run failed every round, so the path was reached in practice.
- **Orphan `csql`.** If the load does not end within 120 s, only its subshell is killed. Not seen.

## Coverage and limits

| Scope | Reviewer | Evidence |
|---|---|---|
| Rulebook, false OK, flake, cleanup | Independent reviewer (`opus`) and coordinator | Source, run logs |
| Detection of broken engines | Coordinator | Eight runs |
| Issue scenario (server and master killed, then `cubrid server start`) | Coordinator | Section 5 of the TC |

- `cubrid-tc-rules-check`: 0 errors, 1 warning about an older commit subject. `bash -n` passed.
- Not run: release build (the author reports 3 of 3 OK), the real CI pod with tmpfs, and `bug_bts_15330` itself.
- The local CTP checkout (`3c2e991`) was 22 commits behind `origin/develop`.
- Budget: bounded, no hard cap enforced. One reviewer agent, about 187k tokens. Coordinator usage was not measured.
