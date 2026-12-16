# CBRD-28873 PR #9287 code review (548d0700b7)

- PR: https://github.com/CUBRID/cubrid/pull/9287 (vimkim, `CBRD-28873` → `develop`, draft)
- Head: `548d0700b71838d5c6a39462f701c6040b9581c5`
- Base and merge base: `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c`
- Comparison: `git diff 5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c 548d0700b71838d5c6a39462f701c6040b9581c5`. 1 file, +2/-1. Patch SHA-256 `f86fe96c930684116dcb44e571f14078d38932c98864939a29879da0079caf28`.
- Shell TC: [cubrid-testcases-private-ex#5897](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5897) at `c454987297c1244e0575e8f939fed07d3a226453`, 2 files, +366. The first pass of this review read `7aef8ce988757da67767c790daa606aabe5820e7`.
- SQL TC: [cubrid-testcases#5149](https://github.com/CUBRID/cubrid-testcases/pull/5149), no changed file.
- Gate: cubrid-pr-flow review attempt 1, 2026-12-16. Second pass after the TC changed; the engine head did not.
- Coverage: [code-review-coverage.md](code-review-coverage.md)

## Verdict

**No confirmed findings** (`no-confirmed-findings`). Blocking count: 0. Follow-up review required: no.

- **The engine change is correct and complete for this issue.** With the fix, no committed change was lost at any of the 14 emulated power failures of a stand-alone process. Without it, the same workload lost the whole table or left a database that did not restart. Server code does not change.
- **The three findings of the first pass are resolved.** All were in the shell TC and its PR. TC commit [`c454987297`](https://github.com/CUBRID/cubrid-testcases-private-ex/commit/c454987297c1244e0575e8f939fed07d3a226453) and the new TC PR body fix them.

| ID | Priority | Was blocking | Finding | State |
| --- | --- | --- | --- | --- |
| [T-1](#t-1) | P3 | Yes (rulebook) | Three counts are tested in `[ ]` without a default value | Fixed |
| [M-1](#m-1) | P3 | No | The description calls every log header write a checkpoint | Fixed |
| [M-2](#m-2) | P3 | No | The TC PR does not say why client-server mode is left out | Fixed |

This result covers the inspected scope. It does not replace CI or the TC merge gate.

## Resolved findings

The descriptions below are those of the first pass, and their links show the TC at that commit.

### T-1

**Three counts are tested in `[ ]` without a default value.**

- **Locations:** [`cbrd_28873.sh` line 134](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/7aef8ce988757da67767c790daa606aabe5820e7/shell/_06_issues/_26_2h/cbrd_28873/cases/cbrd_28873.sh#L134) and [line 149](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/7aef8ce988757da67767c790daa606aabe5820e7/shell/_06_issues/_26_2h/cbrd_28873/cases/cbrd_28873.sh#L149). `dwb`, `headers`, and `removed` come from command substitutions and are tested as `"$dwb"`, `"$headers"`, and `"$removed"`.
- **Rule:** [writing rules](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/7aef8ce988757da67767c790daa606aabe5820e7/shell/rules/writing-rules.md), "Put a command substitution into a variable before you test it with `[ ]`, and quote the variable with a default value inside the test."
- **Impact:** form only. An empty value makes `[` fail, and the TC then takes the NOK branch. The same lines already follow the rule for `rows`, and `expect_none` follows it for `n`.
- **Fix:** give each variable a default that keeps the check failing when the value is missing: `"${dwb:-0}" -ge 1`, `"${headers:-0}" -ge 1`, and `"${removed:-0}" -eq 1` on line 134; `"${dwb:-1}" -eq 0`, `"${headers:-0}" -ge 1`, and `"${removed:-1}" -eq 0` on line 149.
- **Resolution:** lines 135 and 150 now use exactly these defaults. The delta changes no other logic.

The format checker does not look at this rule. It reports 0 errors (see [TC rule check](#tc-rule-check)).

### M-1

**The description calls every log header write a checkpoint.**

- **Location:** [`cbrd_28873.sh` line 21](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/7aef8ce988757da67767c790daa606aabe5820e7/shell/_06_issues/_26_2h/cbrd_28873/cases/cbrd_28873.sh#L21), "when a log header is written while csql runs (checkpoints)".
- **What happens:** the shim records every write at offset 0 of the active log. In stand-alone mode the header is also written before archives are removed ([`log_page_buffer.c` line 6712](https://github.com/CUBRID/cubrid/blob/548d0700b71838d5c6a39462f701c6040b9581c5/src/transaction/log_page_buffer.c#L6712)) and once more at the end of a checkpoint ([line 7952](https://github.com/CUBRID/cubrid/blob/548d0700b71838d5c6a39462f701c6040b9581c5/src/transaction/log_page_buffer.c#L7952)). In my trace of the same workload, several header writes follow each other with almost no data write in between.
- **Impact:** none on the result. The verdict is stricter than its description.
- **Fix:** write "(checkpoints and archive removal)".
- **Resolution:** the description now says this.

### M-2

**The TC PR does not say why client-server mode is left out.**

- **Rule:** [test perspectives](https://github.com/CUBRID/cubrid-testcases-private-ex/blob/7aef8ce988757da67767c790daa606aabe5820e7/shell/rules/test-perspectives.md) ask for a scenario in both modes, and for the reason in the TC PR when a scenario is left out.
- **Why it is not a breach that blocks:** the defect exists only in stand-alone mode, the server code is identical before and after the fix, and the TC description names `cbrd_27093` as the server check. I read `cbrd_27093`: it does check that a server checkpoint syncs the data volume, with the DWB on and off.
- **Fix:** add that sentence to the TC PR body.
- **Resolution:** the TC PR body now gives this reason.

## Why the engine change is safe

The fix moves two statements of [`dwb_write_block`](https://github.com/CUBRID/cubrid/blob/548d0700b71838d5c6a39462f701c6040b9581c5/src/storage/double_write_buffer.cpp#L2108-L2112) out of the `SERVER_MODE` condition, so `num_pages` counts pages in stand-alone mode too.

| The data volume must be synced before | Why it holds now | Evidence |
| --- | --- | --- |
| The next block overwrites the DWB volume | Stand-alone mode flushes each block in the same call that fills it, and [`dwb_flush_block`](https://github.com/CUBRID/cubrid/blob/548d0700b71838d5c6a39462f701c6040b9581c5/src/storage/double_write_buffer.cpp#L2370-L2407) syncs every volume it wrote | 0 unsynced writes at 34 DWB writes; 0 at 219 with three data volumes |
| A checkpoint or shutdown writes the log header | `fileio_synchronize_all` runs first, and `dwb_flush_force` fills and flushes the open block before it reports that everything is synced | 0 unsynced writes at 13 header writes; 0 at 50 with three data volumes |
| The DWB volume is removed | `dwb_destroy` runs after that and flushes any block that is still open | 0 unsynced writes at the removal |

Two reviewers answered this question independently from the source and agreed.

**Other effects I checked**

- **Server:** every `dwb_*` function in `libcubrid.so` has the same instructions at base and head, in release and debug. Only source line numbers differ.
- **Torn pages:** stand-alone restart repaired a half-written page in 6 of 6 runs of the debug build. It wrote and synced the page before it removed the old DWB volume.
- **Statistics:** `Num_data_page_iowrites` of `csql -S` now includes the data volume writes, as in the server. The old value was too low.
- **HA:** `copylogdb` and `applylogdb` use the client library, which has no DWB code. `restoreslave` runs in stand-alone mode and gains the same syncs. No log or disk format changes.
- **Cost:** one more sync for each volume in each 1 MB block. `createdb` with default sizes went from 1 to 520 data volume syncs. Its time stayed within the noise: 12.6 to 22.7 s before, 12.7 to 18.5 s after, 3 runs each on a shared host. I did not repeat the `loaddb -S` and UPDATE measurements of the PR body.

## Power failure emulation

I wrote a separate LD_PRELOAD library for this review. It keeps the old content of each data volume write until that volume is synced. At the chosen point it restores the old content, which drops every unsynced write, and ends the process. The workload inserts 20000 rows and updates all of them 4 times, each statement committed, with `log_buffer_size=2M` and `checkpoint_every_size=2M`.

| Power failure at | Base `5ec2446b1c` (release) | Head `548d0700b7` (release) |
| --- | --- | --- |
| Each running log header write | Points 2 to 6: 330 to 963 writes dropped. The table was unknown or the restart ended with `FATAL ERROR`. | Points 1 to 12: 0 writes dropped. Every committed statement was there. |
| Last log header write (point 13) | 1594 writes dropped. `Unknown class "dba.t"`. | 0 writes dropped. All 20000 rows hold the last update. |
| DWB volume removal at shutdown | 1594 writes dropped. `Unknown class "dba.t"`. | 0 writes dropped. All 60000 rows hold the last update (debug build, three data volumes, 60000 rows). |

I stopped the base run after point 6, because restarts on the damaged database took minutes. `checkdb -S` passed after every head run in this table.

The emulation drops all unsynced data volume writes. A real power failure can keep some of them. It does not drop log or DWB volume writes.

## Testcase review

Runs of the TC at `c454987297`:

| Build | Verdicts 1, 5, 6 | Verdicts 2, 3, 4 |
| --- | --- | --- |
| Base `5ec2446b1c`, release and debug | OK | NOK: writes were not synced at 31 DWB writes, at 11 running header writes, at the last header write, and at the removal |
| Head `548d0700b7`, release and debug | OK | OK |

I used the native testkit in a container. The first pass ran the earlier TC commit on base release, head release, and head debug with the same verdicts, in 17 to 22 s per run.

- **Bug path:** verdicts 2, 3, and 4 fail without the fix, and verdict 1 proves that the events they check happened after data writes. They cannot pass on an empty trace.
- **Premises in comments:** I checked these against the source, and they hold: the 2 MB default of `double_write_buffer_size`, the checkpoint interval raised to the log buffer size ([`log_manager.c` line 1650](https://github.com/CUBRID/cubrid/blob/548d0700b71838d5c6a39462f701c6040b9581c5/src/transaction/log_manager.c#L1650)), one writing thread in stand-alone mode, and the `cbrd_27093` reference.
- **Shim:** it covers the calls the engine uses to write, sync, and remove these files.
- **Placement and files:** correct for a Correct Error issue written in the second half of 2026. Building the shim with `gcc` is fine, because it calls no CUBRID API.
- **Counts with `-ge 1`:** I do not count these as a breach. A comment gives the reason, and the check only proves that the events occurred. All four builds gave 31 DWB writes and 11 header writes.
- **Known wrong results:** none.

### TC rule check

`cubrid-tc-rules-check --repo <checkout> --pr 9287 --base origin/develop --fetch`, exit 0 for both repositories:

```text
cubrid-testcases
cubrid-tc-rules-check origin/tc/pr-9287 (c735b0c550) vs origin/develop (merge-base 02e50a8d66)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.

cubrid-testcases-private-ex
cubrid-tc-rules-check origin/tc/pr-9287 (c454987297) vs origin/develop (merge-base 8750d230df)
PASS: 0 error(s), 0 warning(s), 0 waived, 1 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
```

## Older problems, not from this PR

- **A failed data volume write hangs a stand-alone process.** When every data volume write failed with EIO from the 400th on, `csql -S` was still running after 60 s at base and at head, and I killed it. The block stays marked as full, so `dwb_flush_force` waits for it forever. [CBRD-29023](https://jira.cubrid.org/browse/CBRD-29023) describes a similar endless shutdown of the server when DWB volume writes fail. Check whether its fix covers this case.
- **A failed data volume sync is ignored** ([CBRD-29072](https://jira.cubrid.org/browse/CBRD-29072)). Stand-alone mode now reaches this code too. It loses nothing new, because it did not sync at all before.
- **Header of a permanent volume used for temporary data (source reading only, not run).** The page buffer writes such a page directly, while a checkpoint trusts the DWB and skips the sync. The link to the next volume could be lost. Normal boot reads the volume list from a file instead.

## Backport note

The release branches keep the same code in `double_write_buffer.c`. On `release/11.4`, an `assert (current_flush_volume_info != NULL)` stands inside the `SERVER_MODE` condition before the two moved statements, so the patch may not apply as it is.

## Limits

- The full regression suites were not run here. CI covers them.
- `loaddb -S`, `compactdb`, `restoredb`, and `restoreslave` were checked by source only. They use the same flush functions.
- Review cost was bounded by scope, not by a hard limit: 2 reviewers, about 518000 tokens together. Coordinator usage was not measured.
