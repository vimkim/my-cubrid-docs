# PR #8889 rebase review coverage (head `5ce783e7e6`)

Review snapshot: base `09a34bf50ca317cba348ee11144a18094b6ddddf`, head `5ce783e7e6879cba73c064c122ae27ccca658ec6`, merge base `09a34bf50ca317cba348ee11144a18094b6ddddf`. Previous reviewed head `d8ddca38888f8e3891d869aa145cb73ee73c2268`.

## Changed paths (PR diff)

| Path | Reviewer | Invariant | Evidence | Result | Remaining |
|---|---|---|---|---|---|
| `src/storage/heap_oos.cpp` | reviewer-heap (sonnet); reviewer-locator (opus) for the shared question | The early `S_DOESNT_FIT` fires exactly when the old late return did, before any OOS page is fixed. Its inputs and callers are unchanged by `develop`. | Range-diff `=`; function hashes; CONSUME call-site set identical at three revisions; ctest | Cleared | none |
| `src/transaction/locator_sr.c` (helper and four grow sites) | reviewer-locator | D1–D3 of the delta review still hold: area ≥ old size, and the descriptor check is satisfied | `develop` hunks in `locator_sr.c` are disjoint from the PR hunks; `locator.[ch]` and `LC_COPYAREA_*` unchanged | Cleared | none |
| `unit_tests/oos/sql/test_oos_sql_visible_version.cpp` | coordinator | Compiles and passes on the new base | Build; `ctest -R test_oos_sql` 27/27, `OosSqlVisibleVersion` 8/8 | Passed (one `-Wsign-compare` warning, minor) | none |

## Incremental diff (`d8ddca3888..5ce783e7e6`)

| Path group | Owner | Result |
|---|---|---|
| The 2 PR commits | coordinator | Patch-identical (range-diff `=`) |
| 159 `develop` files (41 commits `95d0fdc4cc..09a34bf50c`) | reviewer-heap (`heap_file.*`, `heap_oos.cpp`, `oos_file.*`, `slotted_page.c`, `page_buffer.c`, loaddb); reviewer-locator (`locator*`, `src/communication/`, `vacuum.c`, `log_*`, `recovery.c`) | Not re-reviewed as code. Checked only for interaction with the PR. The parser, optimizer, parallel-scan, broker, PL and connection changes have no path into `heap_record_replace_oos_oids` with the CONSUME policy or into the locator grow sites (R1/R2). |

## Shared challenge

The question: after the rebase, can a caller mishandle the early `S_DOESNT_FIT` in a way the old base did not allow?
- reviewer-heap (sonnet): **no**. The CONSUME call-site set and its caller functions are byte-identical, and every new `develop` read path is DONT_CONSUME.
- reviewer-locator (opus): **no**. The predicate is equivalent case by case to the old late return, and every new `develop` path is filtered by DONT_CONSUME before the check.

## Not applicable

- Recovery and HA: the PR writes no log record, dirties no page, and changes no protocol or on-disk format (R5).

## Coverage limits

- CTP regressions are not run here; CI runs separately.
- The `develop`-broken vacuum-server unit tests could not run.
