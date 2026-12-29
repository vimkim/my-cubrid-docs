# Testcase Review Report — CUBRID/cubrid-testcases-private-ex#6196 (CBRD-29145)

**Question:** does the new shell testcase catch the `cleanfiledb -c` defect of CBRD-29145, and does it give a stable result on a fixed engine?

**Result:** yes, within the inspected scope. All 10 checks pass on the fixed debug build, and the testcase fails on builds without the fix. No blocking defect was found. The improvements below are optional.

- **PR:** [CUBRID/cubrid-testcases-private-ex#6196](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6196), testcase of engine PR [CUBRID/cubrid#9515](https://github.com/CUBRID/cubrid/pull/9515)
- **Reviewed on:** 2026-12-29 (Asia/Seoul)
- **Base / merge base:** `cdc4baa02ae6e4397353ccf6da8dd12cc6cdf560`
- **Head:** `a858ff6b3d70c29517ad3d55017a39dc600e8836`
- **Changed file:** `shell/_06_issues/_26_2h/cbrd_29145/cases/cbrd_29145.sh` (+266)
- **Engine under test:** head `24dee3a647a4dd14ce2e519cd74c1db6ea9e54c9`, base `2d59fee350e64b0923450329070bdbd8b666161d`
- **Engine review:** [code-review.md](code-review.md)

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` (P0: 0, P1: 0, P2: 0)
- **Follow-up review required:** `no`

## What the testcase proves

| Checks | Behavior | Why the verdict is reliable |
|---|---|---|
| 1-3 (debug) | With fault injection 200005, the listing marks the files of `t_drop`, `-c` fails and no file disappears | Check 3 compares the full `-l` list of heap, B-tree and out-of-row files before and after, and first requires an `OOS` file to be present |
| 4-5 (debug) | With the fault off, `-c` destroys only the orphan heap and `t_drop` is readable | Positive control for the failure case |
| 6-9 (all builds) | During an uncommitted `DROP TABLE`, `-c` destroys only the orphan heap, logs -1194, and the table is whole after `ROLLBACK` | The session is open before `cleanfiledb` starts and is closed after it, so the two operations overlap |
| 10 (all builds) | `checkdb -S` passes | A sanity check only: an earlier review saw it pass on the unfixed engine too |

## Checks run

The testcase ran unmodified through `cubrid-testkit` (native shell family, contained, one disposable install per attempt).

| Engine build | Result |
|---|---|
| `24dee3a647`, debug | 10 OK / 0 NOK, in 2 of 2 runs |
| `24dee3a647`, release | 5 OK / 0 NOK. The fault-injection checks are skipped, as the testcase intends. Built with `-Wno-error=return-local-addr` because GCC stops on `src/object/object_domain.c`, which neither PR changes |
| `2d59fee350`, debug, unmodified | 8 NOK / 2 OK (`t_drop` whole after check 1, and `checkdb`). During the uncommitted `DROP`, `cleanfiledb -c` destroyed 5 files (2 heaps, 1 heap overflow, 2 B-trees) and reported success. The server crashed when `t_drop` was read after the `ROLLBACK` |
| `2d59fee350`, debug, with only the 200005 injection point added to the old `file_is_valid_heap_file ()` | 3 NOK. `cleanfiledb -c` exited with a success summary after destroying 82 files (39 heaps, 1 heap overflow, 42 B-trees), including those of system catalogs. The server then stopped responding and the testcase took its abort path |
| CI run [51540991003](https://github.com/CUBRID/cubrid/actions/runs/51540991003), optdebug, CTP | 10 OK / 0 NOK in 9.5 s |

The fourth row matters because fault injection 200005 is new in the engine PR. On the unmodified base, checks 1-3 fail simply because the injection point does not exist. With the point added to the old code, they fail because of the original defect.

Other checks:

- `cubrid-tc-rules-check`: 0 errors, 1 warning (commit title form).
- `bash -n`: passed. The file mode is 100755.
- After each run the database registry was empty.
- The three failing shell testcases of the CI run (`_06_partition_extend`, `check_option`, `cbrd_28802`) are different testcases, which `cubrid-tc-health` classifies as flaky.

## Optional improvements (P3, non-blocking)

Line numbers refer to `cbrd_29145.sh` at the reviewed head. Suggestions 1 to 5 were tried on the fixed debug build and gave the stated result.

1. **Lines 162-167: out-of-row values are compared by length only.** `sum(bit_length(big))` still matches if the bytes are wrong but the length is right. The rulebook asks for a comparison of the values. `select sum(decode(big, cast(repeat('ab', 20000) as bit varying), 1, 0)) from t_drop using index none` returned 100.
2. **Every `cleanfiledb` call uses `-C`: standalone mode is not covered.** The rulebook asks for both modes when a feature works in both. After line 256, an orphan heap plus `cubrid cleanfiledb -S -c` returned 0 and destroyed 1 heap. Otherwise the PR body should say why it is left out.
3. **Lines 232-254: only `ROLLBACK` is covered.** The JIRA reproduction also has `DROP`, `-c`, then `COMMIT`, which crashed the unfixed server. On the fixed build the commit succeeded, the class was gone and the other table was intact. The PR body does not mention the omission.
4. **Line 247: `-gt` accepts any increase of -1194.** One `-c` skips the one locked class once, and the count went from 0 to 1. `-eq $((before + 1))` is exact.
5. **Line 245: the release build trusts the summary only.** Nothing checks afterwards that the orphan heap is gone. A listing after `-c` returned no file.
6. **Lines 101-114: an early death of the csql session ends the script silently.** If csql is killed before line 104, the write to the fifo raises SIGPIPE. The script then stops without a NOK and without cleanup. A stand-alone probe of the same fifo pattern exited with 141 and left only the earlier OK line. It needs an outside kill: an engine crash during `-c` is already reported by line 245. `trap '' PIPE` avoids it.
7. **Lines 235 and 245: no time limit while the DROP session is open.** If the engine ever waited for the class lock, the testcase would run into the CTP timeout. This is reported as a NOK, but slowly. `timeout` gives a direct verdict. Not executed.
8. **Titles.** The rulebook form is `Add testcase for ...`. The PR title becomes the squash commit title, so it can still be changed.

## Coverage and limits

| Scope | Reviewer | Result |
|---|---|---|
| Whole script: verdict strength, flakiness, cleanup, rulebook, issue coverage | Coordinator and one independent static reviewer (`sonnet`) | Complete. Both found no blocking defect |
| Engine paths behind the verdicts (`file_manager.c`, `util_cs.c`, `fault_injection.c`) | Same | Complete for the paths the testcase uses |
| WAL, recovery and HA | Not applicable | The change is a test script only |

- `cubrid-static-check` was not run: it analyzes C/C++ changes, and this PR has none.
- VM daily was not reproduced. The local runs used a heavily loaded host (load average above 500 on 80 CPUs during the debug runs), which gives some evidence against timing problems.
- The local CTP checkout was 24 commits behind `cubrid-testtools` `develop`. The helpers the testcase uses were present.
- A class that another transaction is creating is not tested. The engine PR states that it has no deterministic reproduction.
- The first local attempt stopped in preflight because the runtime environment was not initialized. It ran no testcase.

## Budget

Bounded mode. No hard cap was enforced. One specialist agent was used, with no retries. Its report lists 304,226 tokens; coordinator usage was not measured.
