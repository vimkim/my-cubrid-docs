# PR #8889 delta review: grown fetch area sized for the object and its descriptor (CBRD-28550)

**Goal:** `cubrid-pr-flow` Option-A minor-cleanup verification for [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889) at head `d8ddca3888`. This round checks that the cleanup commit introduced no P0, P1 or P2 regression.

**Previous review:** [pr-8889-review.md](pr-8889-review.md), at head `475cec71b2`, found no confirmed defect and two minor items.

**Result:** no confirmed defect. The delta resolves both earlier minor items:
- O-1, the descriptor-window third fetch, is fixed.
- A test now covers a stub length that disagrees with its chain.

The new copy-area size is never smaller than the old one at any site, and it exactly satisfies the descriptor check in `locator_return_object_assign`. Only three non-blocking nits remain.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Findings:** P0 0, P1 0, P2 0, P3 0 confirmed. Three non-blocking minor items are listed below.
- **Follow-up review required:** no.

## Snapshot

| Item | Value |
|---|---|
| Base (`develop`) | `7249e2e4b4f41bb097d56529e5eadab95ef66cdd` (unchanged since the previous round) |
| Previous head | `475cec71b21c883a220487aa6e1f12c5231b8695` |
| Head | `d8ddca38888f8e3891d869aa145cb73ee73c2268` |
| Merge base | `95d0fdc4ccc8896717d4ef21d7399a975ab01d36` |
| Delta | `git diff 475cec71b21c883a220487aa6e1f12c5231b8695 d8ddca38888f8e3891d869aa145cb73ee73c2268`: `src/transaction/locator_sr.c` (+23/−4), `unit_tests/oos/sql/test_oos_sql_visible_version.cpp` (+147). SHA-256 `2067f4e3c0ecce2ac61bf49b38b8b98b0547620eb687e01a7709d96c4eacb1c9` |
| Full PR diff | `src/storage/heap_oos.cpp`, `src/transaction/locator_sr.c`, `unit_tests/oos/sql/test_oos_sql_visible_version.cpp`. SHA-256 `8b4e53824a899c686a438fb3c16dc6ab577ba0f1490bc9950d171218af871783` |
| Review date | 2026-12-02 |

`src/storage/heap_oos.cpp` is unchanged in the delta. The previous review's findings on it still apply.

## What the delta changes

The commit adds a new static helper, [`locator_copyarea_length_for_one_object ()`](https://github.com/CUBRID/cubrid/blob/d8ddca38888f8e3891d869aa145cb73ee73c2268/src/transaction/locator_sr.c#L2323-L2339). It returns `DB_ALIGN (len, MAX_ALIGNMENT) + sizeof (LC_COPYAREA_ONEOBJ) + sizeof (LC_COPYAREA_MANYOBJS)`, and four `S_DOESNT_FIT` grow sites now use it:

- `xlocator_fetch` ([L2759](https://github.com/CUBRID/cubrid/blob/d8ddca38888f8e3891d869aa145cb73ee73c2268/src/transaction/locator_sr.c#L2759))
- `xlocator_fetch_lockset`, two sites (L3359 and L3456). The second previously used the unaligned `len + sizeof (*mobjs)`.
- `xlocator_fetch_lockhint_classes` (L14045)

Two unit tests are added:
- `ClientFetchRetryAreaLeavesRoomForObjectDescriptor` drives an OOS row into the descriptor window and expects one `oos_read_many`.
- `StubLengthDisagreeingWithChainFailsOnRetry` corrupts an in-memory stub length. It expects `S_DOESNT_FIT` with no read, then `S_ERROR` with `ER_HEAP_OOS_CORRUPTED_RECORD` on the retry.

## Safety facts

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| D1 | The new size is at least the old size at every site: +44 bytes at three sites, and `align8(len) + 96` instead of `len + 52` at the second lockset site. No site can loop more or allocate less than before. | Coordinator and reviewer source reading; `sizeof (LC_COPYAREA_ONEOBJ)` = 44 and `sizeof (LC_COPYAREA_MANYOBJS)` = 52, measured by the reviewer's probe compiled with the project flags | 3 + 4 (sizes) |
| D2 | The size exactly satisfies `locator_return_object_assign`. `LC_RECDES_IN_COPYAREA` sets `area_size = length − sizeof (MANYOBJS)`, and the check is `area_size < align8 (len) + sizeof (ONEOBJ)`. The new length L ≥ align8(len) + 44 + 52 gives `area_size ≥ align8 (len) + 44`. Network-page rounding and cached areas only add room. | Source: `locator.h` `LC_RECDES_IN_COPYAREA`, `locator_sr.c:2352` | 3 |
| D3 | `-nxobj.recdes.length` at each site is the heap's `-needed` value (`spage_get_record`, `overflow_file.c` REC_BIGONE, `heap_record_replace_oos_oids`), the same input as before. The descriptor-misfit path leaves `recdes.length` positive and still takes the unchanged `+= DB_PAGESIZE` branch. The lockset and lockhint grow branches run only when `num_objs == 0`. | Reviewer and coordinator source reading | 3 |
| D4 | The arithmetic stays in `size_t` (`DB_ALIGN` with `MAX_ALIGNMENT = sizeof (double)`) and narrows to `int` on return, exactly as the old inline assignment did. There is no new signed-overflow UB. | Reviewer probe; the sign-compare warning in the test confirms `DB_ALIGN` is unsigned | 4 |
| D5 | Sites the delta leaves unchanged (`xlocator_fetch_all` L3134, `xlocator_lock_and_fetch_all` L14601) need no change, because they never run the `locator_return_object_assign` descriptor check. | Source | 3 |
| D6 | Non-OOS records (big records, REC_BIGONE, class objects) take the same path. The only effect is at most one extra network page in the rare boundary case, and that case no longer needs a third fetch. Only used bytes go on the wire. | Source | 3 |

## Confirmed findings

None.

## Minor findings (non-blocking)

1. **Test warning.** The new test at [`test_oos_sql_visible_version.cpp:567`](https://github.com/CUBRID/cubrid/blob/d8ddca38888f8e3891d869aa145cb73ee73c2268/unit_tests/oos/sql/test_oos_sql_visible_version.cpp#L567) compares `DB_ALIGN (length, MAX_ALIGNMENT)` (`size_t`) with `const int target`. The `debug_gcc` build reports `-Wsign-compare`. Casting `DB_ALIGN` to `int`, or making `target` a `std::size_t`, removes it.
2. **Untested sites (informational).** Only the `xlocator_fetch` site is exercised. The two `xlocator_fetch_lockset` sites and the `xlocator_fetch_lockhint_classes` site get the same one-line substitution and are covered by D1–D3 only.
3. **Overflow near 2 GiB (pre-existing, not actionable here).** For an expanded record within about one network page of `INT_MAX`, `locator_allocate_copy_area_by_length` overflows its `int` rounding (`locator.c:406-420`). That can return a too-small cached area and loop. The base has the same window; the delta moves its lower edge by 44 bytes. It needs a row of about 2 GiB, so it is not practically reachable. A guard belongs in a separate change if wanted.

## Status of the previous round's minor items

| Item | Status |
|---|---|
| O-1: descriptor-window third fetch in `xlocator_fetch` | Fixed by the helper. The new test passes at head (one read). Its old-code arithmetic gives two reads (level 3; the delta was not replayed at `475cec71b2`). |
| Missing test for a corrupt chain behind the early `S_DOESNT_FIT` | Added: `StubLengthDisagreeingWithChainFailsOnRetry` passes |

## Coverage and verification

| Path / invariant | Owner | Evidence | Result |
|---|---|---|---|
| `locator_sr.c` helper and four grow sites (D1–D6) | coordinator + delta-locator reviewer (sonnet), independently | Source; size probe | Cleared |
| `test_oos_sql_visible_version.cpp`, two new tests | delta-locator reviewer + coordinator (execution) | ctest passed; the reviewer traced keep_recdes_buffer, latch-watcher handoff, convergence and determinism | Cleared, with nit 1 |
| `heap_oos.cpp` | unchanged in the delta | Previous review | Carried forward |
| Recovery / HA | not applicable | Server-side copy-area sizing only. No log, page or protocol-format change, and the client copes with any area length. | N/A |

Checks run by the coordinator at `d8ddca3888` (worktree fast-forwarded from `475cec71b2`, clean), preset `debug_gcc`:

| Check | Result |
|---|---|
| `just build-and-install` | passed. One warning in the changed files: `-Wsign-compare` at `test_oos_sql_visible_version.cpp:567` (nit 1) |
| GNU `indent` 2.2.11 `-l120 -lc120` on `locator_sr.c` | 0-line diff |
| `astyle` (codestyle.sh options) on the test file | 0-line diff |
| `ctest --no-tests=error -V -R test_oos_sql` | 27/27 passed. `OosSqlVisibleVersion` passed 8/8, including both new tests |

Not run:
- The new descriptor test against the old `locator_sr.c`. Discrimination rests on the level 3 arithmetic: two reads before the fix, one after.
- The lockset and lockhint sites (no test).
- CTP regressions. The CI `/run all` for this head is managed separately by `cubrid-pr-flow`.

## Budget accounting

- **Mode:** bounded. No hard cap was enforced.
- **Agents:** one reviewer (sonnet, ≈151k tokens, 40 tool calls). That exceeded its ~20–25 tool-call target.
- **Coordinator usage:** not measured.
