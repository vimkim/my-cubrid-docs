# CBRD-28849 PR #9439 review coverage (f1da81f7c4)

Companion of [code-review.md](code-review.md). Engine paths are at `f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f`. The reviewers read `602388fd6dd561caf3a201418b1403b99e8ce3ca`, which has the same patch.

| Path | Owner | What must hold | Evidence | Result |
| --- | --- | --- | --- | --- |
| `src/storage/disk_manager.c`, `disk_format` | Storage and concurrency; recovery and HA | The link is on disk before `boot_Db_parm` counts the volume | Source, crash points, held-write runs | SC-1; RH-1 (older) |
| `src/storage/page_buffer.c`, `pgbuf_rv_flush_page` | Both | `boot_Db_parm`, then the link, then the removal | Source, crash points, server restart rollback | Holds, except the pattern of SC-1 (source only) |
| `src/storage/file_io.c`, `file_io.h` | Both (shared question) | A new volume may bypass DWB | Two independent source answers, crash points, injected EIO | Holds; SC-3 |
| `src/storage/double_write_buffer.cpp` | Storage and concurrency | Page count in stand-alone mode (#9287) and comments | Source; separate review of #9287 | Holds |
| `src/base/fault_injection.c`, `.h`; `disk_add_volume` | Storage and concurrency | Code 100006 acts in debug builds only | Source, TC and probe runs | Holds |
| `shell/_06_issues/_26_2h/cbrd_28849/cases/cbrd_28849.sh` | Coordinator | Reaches the bug path; follows the rulebook | Runs with and without the fix, rulebook read | T-1, T-2 |
| `shell/_06_issues/_26_2h/cbrd_28849/cases/io_order.c` | Coordinator | Records the right calls and files | Source, agreement with an independent shim | Holds |
| `cubrid-testcases` `tc/pr-9439` | Coordinator | No change | Checker, PR file list | Nothing to review |

## Roles

| Role | Reviewer | Status |
| --- | --- | --- |
| Systems, storage, concurrency | Opus | Complete by source |
| Recovery, HA | Sonnet | Complete by source |
| Runtime checks, testcase, decisions | Coordinator | Complete |

Two reviewers cover the usual five roles because the change adds one ordering rule in a few functions. HA has no changed path: the new sweep is compiled out of the client library that the HA tools use.

Reviewer usage was about 537000 tokens together. Coordinator usage was not measured. Cost was bounded by scope. No hard limit was set or enforced.

## Checks

| Check | Engine | Result |
| --- | --- | --- |
| `cubrid-static-check` | `f1da81f7c4` | 1 complexity item, not a defect |
| `cubrid-tc-rules-check`, both TC repositories | | 0 errors, 0 warnings |
| `cbrd_28849`, native testkit, debug | `f1da81f7c4` | 8 of 8 OK |
| `cbrd_28849`, native testkit, debug | `a87e82f1bf` (no fix) | 4 NOK, as the TC describes |
| Header write held during `addvoldb -C`, DWB off | `f1da81f7c4` | Restart refused, 2 of 2; the control restarts |
| Same | `f1da81f7c4` merged with #8961 | Restarts |
| Previous volume with temporary data, DWB on | `f1da81f7c4`, `a87e82f1bf` | Restart refused in both |
| Same | `f1da81f7c4` merged with #8961 | Restarts |
| Crash points in stand-alone mode, 8 disk states each | `602388fd6d` | 278 points, 2224 states, none refused |
| Same | `a87e82f1bf` (no fix) | 193 points, 1544 states, 76 refused |
| Rollback at server restart, then adding a volume again, `checkdb` | `602388fd6d` | Order right with DWB on and off; data whole |
| Same | `a87e82f1bf` (no fix) | Order wrong with DWB on and off |
| EIO on a synchronization of the new volume | `f1da81f7c4` | Volume removed, database usable; SC-3 |
| Release build, restore, performance, full regression suites | | Not run |

The crash-point run without the fix left out the addition with DWB on, because its 323 events made it much longer.

## Runs that proved nothing

| Run | Why it does not count |
| --- | --- |
| Random exits during 15 additions | The exit is so rare that none happened |
| First held-write runs | The held write was one that owns the page latch, so it cannot race |
| Held-write runs of 10 seconds without the clock correction | The checkpoint overran its time slice and flushed the page again, so the link was written |
| Held-write runs that reported "not synchronized" without a held write | The shim had skipped its copies. A run now counts only when the hold is recorded. |
| Two refused restarts in traced runs | `cub_master` had restarted the server, and its recovery changed the files being copied |

## Candidates not accepted as findings of this PR

| Candidate | From | Decision |
| --- | --- | --- |
| Previous volume with temporary data (RH-1) | Recovery, HA | Confirmed, but older and owned by #8961 |
| A write in progress leaves the link in the buffer (RH-2) | Recovery, HA | Same as SC-1 |
| A failed synchronization does not stop the removal of the file (SC-2) | Storage | Right by source, not run. No worse than before. Described in the report. |
| The direct sweep does not check the volume number (SC-4) | Storage | Not reachable: log volumes are created before DWB exists |
| `boot_dbparm_save_volume` and `disk_format` ignore some synchronization results | Both | Older code |
| Older DWB pages overwrite the new volume | Both | Disproved: DWB is flushed while the number is not mounted |
