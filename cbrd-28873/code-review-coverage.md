# CBRD-28873 PR #9287 review coverage (548d0700b7)

Companion of [code-review.md](code-review.md). Engine paths are at `548d0700b71838d5c6a39462f701c6040b9581c5`, and the TC is at `c454987297c1244e0575e8f939fed07d3a226453`. The first pass read the TC at `7aef8ce988757da67767c790daa606aabe5820e7`; the second pass read the delta and ran the TC again.

| Path | Owner | What must hold | Evidence | Result |
| --- | --- | --- | --- | --- |
| `src/storage/double_write_buffer.cpp`, `dwb_write_block` | Storage and recovery; concurrency and HA (shared question) | In stand-alone mode, data volume pages are durable before the DWB volume is reused, the log header advances, or the DWB volume is removed | Two independent source answers, power failure emulation at base and head | Holds |
| Same hunk, server build | Concurrency and HA | No change in server behavior | Preprocessed text, `libcubrid.so` instruction comparison (release, debug) | Holds |
| Same function, DWB recovery at restart | Storage and recovery | A torn page is repaired and synced before the old DWB volume is removed | 6 torn-page restarts, debug build | Holds |
| `shell/_06_issues/_26_2h/cbrd_28873/cases/cbrd_28873.sh` | Testcase | Reaches the bug path; follows the rulebook | Runs at base and head (release, debug), rulebook read, delta read | Holds. T-1, M-1, and M-2 are fixed. |
| `shell/_06_issues/_26_2h/cbrd_28873/cases/synctrace.c` | Testcase | Records the right calls and files | Source, agreement with an independent shim | Holds |
| `cubrid-testcases` `tc/pr-9287` | Coordinator | No change | Checker, PR file list | Nothing to review |

## Roles

| Role | Reviewer | Status |
| --- | --- | --- |
| Systems, storage, recovery | Opus | Complete by source |
| Concurrency, HA, testcase | Sonnet | Complete by source |
| Runtime checks, rulebook decision, second pass | Coordinator | Complete |

The role count is below the usual five because the engine change is 2 lines in one function.

## Checks

| Check | Result |
| --- | --- |
| `cubrid-static-check` base to head | 0 new findings |
| `cubrid-tc-rules-check`, both TC repositories | 0 errors, 0 warnings |
| `cbrd_28873`, native testkit, head release and debug | 6 of 6 OK in each |
| `cbrd_28873`, native testkit, base release and debug | Verdicts 2, 3, 4 NOK; 1, 5, 6 OK |
| Power failure at 13 log header writes, head release | No committed change lost |
| Power failure at the DWB removal, head debug, three data volumes | No committed change lost |
| Power failure at header writes 2 to 6, at the last header write, and at the DWB removal, base release | Table lost or restart failed |
| `createdb` sync count and time, base and head release | 1 and 520 data volume syncs; time within noise |
| Failing data volume writes, base and head release | Both still running after 60 s (older problem) |
| Full regression suites | Not run; left to CI |
| `loaddb -S` and UPDATE performance | Not repeated |

Builds were the existing clean builds of the two commits: `11.5.0.3515-5ec2446` and `11.5.0.3516-548d070`.

## Candidates not accepted

| Candidate | Reason |
| --- | --- |
| A page bypasses the DWB while a checkpoint reports all volumes synced | Only pages with temporary purpose do; older behavior, listed in the report |
| A second thread races on `num_pages` in stand-alone mode | No daemon or worker pool exists there |
| `current_flush_volume_info` is NULL at the moved statements | Slots are sorted by volume, and a skipped volume never reaches them |
| The statistic is counted twice | DWB and direct writes exclude each other |
| `-ge 1` in verdicts 1 and 5 breaks the rule on exact counts | The comment gives the reason, and the check only proves occurrence |
