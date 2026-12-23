# CBRD-28849 PR #9439 review coverage (e1eb2585c9)

Companion of [code-review-e1eb2585c9.md](code-review-e1eb2585c9.md). It covers the changes from `f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f` to `e1eb2585c9f91a54a2b9c06591b1b0a4722b6359`. The [earlier coverage](code-review-coverage.md) holds for the unchanged part of the patch.

| Path | Owner | What must hold | Evidence | Result |
| --- | --- | --- | --- | --- |
| `src/storage/page_buffer.c`, `.h`, `pgbuf_flush_and_wait` | Concurrency and storage; systems and recovery (shared question) | On success, the current contents reach the disk with the next synchronization | Two independent source answers, held-write runs | Holds |
| `src/storage/disk_manager.c`, `disk_set_link` | Both | An error rolls the addition back completely | Source, injected EIO in 13 settings | Holds; SC-5 |
| `src/storage/page_buffer.c`, `pgbuf_rv_flush_page` | Both | A returned error does not stop the rollback | Source, injected EIO, release and debug | Holds; the debug assertion is older |
| `src/storage/file_io.c`, `fileio_format` | Systems and recovery | The real error is reported | Source, injected EIO | Holds (SC-3 fixed) |
| `src/storage/disk_manager.c`, `disk_reserve_sectors` | Systems and recovery | I/O errors of an extension are expected errors | Source, injected EIO | SC-5 |
| `cbrd_28849.sh` | Coordinator | Reaches the bug path; follows the rulebook | Three runs, rulebook read | Holds; T-3 |
| `cubrid-testcases` `tc/pr-9439` | Coordinator | No change | Checker, PR file list | Nothing to review |

## Roles

| Role | Reviewer | Status |
| --- | --- | --- |
| Concurrency and storage | Opus | Complete by source |
| Systems, recovery, HA | Sonnet | Complete by source |
| Builds, runs, testcase, decisions | Coordinator | Complete |

Two reviewers are enough because the delta is one function and the error paths around it. They got the same shared question, did not see each other's answers or the earlier report, and agreed.

Reviewer usage was about 483000 tokens together, over the target of 150000 each. Coordinator usage was not measured. No hard limit was set or enforced.

## Checks

| Check | Build | Result |
| --- | --- | --- |
| `cubrid-static-check` | this head | 1 complexity item, not a defect |
| `cubrid-tc-rules-check`, both TC repositories | | 0 errors, 1 warning (T-3) |
| `cbrd_28849`, native testkit | this head, debug / release | 10 of 10 / 6 of 6 OK |
| `cbrd_28849`, native testkit | `a87e82f1bf` (no fix), debug | 6 of 10 NOK, as the TC describes |
| Header write held during `addvoldb -C`, DWB off | this head, debug (2 runs) and release | Restarts with 155000 rows |
| Same, DWB on | this head, debug | The link is written before `_vinf`; no restart from lost-power contents |
| EIO on a synchronization of the new volume | this head, debug | Right message, volume removed |
| EIO on the write of the previous header, `addvoldb -S` and `-C`, once or always | this head, debug and release | Rolled back, or a debug assertion that is older; every restart is clean |
| Same, automatic extension | this head, debug and release; no fix, debug | SC-5 |
| Trial merges | develop `e72c343e67`, #8961 `6af0168145` | Clean; one conflict in `pgbuf_rv_flush_page` |
| Real power failure, restore, performance, full regression suites | | Not run |

## Runs that proved nothing

| Run | Why it does not count |
| --- | --- |
| First runs with a failing header write | The shim did not catch the write call of the stand-alone mode, so nothing failed. Later runs count only when the shim logs the failure. |
| First testcase attempt | The runner stopped in its own setup, before the test |
| First release build | Stopped by an older compiler warning in a file outside the PR |

## Candidates

| Candidate | From | Decision |
| --- | --- | --- |
| A failed link write reaches the assertion in `disk_reserve_sectors` | Both, separately | Confirmed as SC-5, P3 |
| A rollback that cannot write the header reports media recovery or stops a debug build | Systems and recovery | Confirmed by a run. The handling is older. Described under SC-5. |
| A failed synchronization inside DWB is ignored | Both | Older code |
| An old `ER_IO_SYNC` hides an out-of-space error | Coordinator's question | Disproved by source |
| Endless wait or lost wake-up in the new loop | Coordinator's question | No path found |
