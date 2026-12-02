# PR #8889 rebase review: OOS chunks read once on a client-fetch retry (CBRD-28550), head `5ce783e7e6`

**Goal:** This is the `cubrid-pr-flow` self-review gate, attempt 2, for [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889) at the pinned head `5ce783e7e6`. The incremental diff from the previously reviewed head `d8ddca3888` was checked first.

**Result:** no confirmed defect. Since `d8ddca3888`, the PR has only been rebased onto `develop` `09a34bf50c`. `git range-diff` shows both PR commits patch-identical (`=`). The PR diff differs from the reviewed one only by a −2 line hunk offset in `heap_oos.cpp`.

Two independent reviewers (opus and sonnet) traced the 41 `develop` commits now under the PR. Neither found a path where they change the PR's early `S_DOESNT_FIT` predicate, its callers, or the copy-area sizing.

The build and unit tests at the head confirm the PR code. `test_oos_sql` passed 27/27, and `OosSqlVisibleVersion` passed 8/8.

The previous rounds had no blocking finding, so there is nothing to re-verify as fixed.

Separately, the review found a compile break in `develop` itself, outside this PR. It is described under [Pre-existing issues](#pre-existing-issues-not-attributable-to-this-pr).

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Findings:** P0 0, P1 0, P2 0, P3 0.
- **Minor (non-blocking):** one item, carried from the previous round and still present at the head (see [Minor findings](#minor-findings-non-blocking)).
- **Follow-up review required:** no. Every assigned invariant has a terminal result. No material unverified risk remains.

## Snapshot

| Item | Value |
|---|---|
| Base (`develop`) | `09a34bf50ca317cba348ee11144a18094b6ddddf` |
| Head | `5ce783e7e6879cba73c064c122ae27ccca658ec6` |
| Merge base | `09a34bf50ca317cba348ee11144a18094b6ddddf` |
| Previous reviewed head | `d8ddca38888f8e3891d869aa145cb73ee73c2268`, merge base `95d0fdc4ccc8896717d4ef21d7399a975ab01d36`. See [pr-8889-delta-review.md](pr-8889-delta-review.md) and [pr-8889-review.md](pr-8889-review.md). |
| Incremental diff | `git diff d8ddca38888f8e3891d869aa145cb73ee73c2268 5ce783e7e6879cba73c064c122ae27ccca658ec6`. This is a rebase that brings in 41 `develop` commits (159 files). SHA-256 `56e8b2502d27d90e1c5307bf9081794e975af336b2f044dab0d05725fc896f9b`. |
| Range-diff | `git range-diff 95d0fdc4cc..d8ddca3888 09a34bf50c..5ce783e7e6` gives `475cec71b2 = f9422e0a5c` and `d8ddca3888 = 5ce783e7e6` |
| PR diff | `git diff 09a34bf50ca317cba348ee11144a18094b6ddddf 5ce783e7e6879cba73c064c122ae27ccca658ec6` covers `src/storage/heap_oos.cpp` (+86/−28), `src/transaction/locator_sr.c` (+23/−4) and `unit_tests/oos/sql/test_oos_sql_visible_version.cpp` (+287). SHA-256 `589497d966a324101c26446d513c10f6727897a051ef2fea26102368841b9bcb`. With `index` lines and hunk headers ignored, it equals the previously reviewed PR diff. |
| Review date | 2026-12-03 (Asia/Seoul) |

## What changed since the previous review

The PR's own code did not change. The new base brings in `develop` changes to files the PR touches, or to code it depends on:

| `develop` commit | What it changes | Interaction with the PR |
|---|---|---|
| `2c48c513d8` CBRD-28426 (#8782) | `locator_lock_and_get_object_with_evaluation` now copies (COPY) into `recdes_local` when it has a scan cache, and calls `heap_clean_get_context` before reevaluation. `locator_mvcc_reeval_scan_filters` now copies with `cache_last_fix_page = false`. | None. Every one of these reads uses `HEAP_RECDES_DONT_CONSUME_RAW_BYTES`, so `heap_record_replace_oos_oids` returns `S_SUCCESS` at `heap_oos.cpp:686-691` before any PR code runs. Even without that guard, `recdes_local` has `data == NULL`, which makes `keep_recdes_buffer` false (`heap_file.c:33964`), so the predicate lets the scan cache area take the record. |
| `db2840352a` CBRD-28012 (#8841) | `heap_oos_delete_unreferenced` logs a heap-named reclaim intent (`oos_log_heap_reclaim_intent`). It no longer waits for the heap header while it holds heap data pages. | None. That is a write path. `oos_read_many` fixes only OOS pages (READ) and never the heap header. The PR's read order is unchanged: the heap page is held, then the OOS pages are read. On `S_DOESNT_FIT`, the PR fixes no OOS page at all. |
| `f4c1a82107` CBRD-27761 (#8251) | The bestspace map rewrite (`heap_file.c` +6467). | None. Per-function hashes of `heap_file.c` show every get, scan and clean function, `heap_init_get_context`, `heap_prepare_recdes_copy_area` and the scan-cache area helpers unchanged between the two bases. |
| `09a34bf50c` CBRD-28259, `9ed79ff45c` CBRD-28268 | Server-side loaddb; `createdb -r` OOS threshold. `has_errors_filtered_for_insert` is removed from `locator_sr.c`. | None. Neither has an OOS read-expansion caller. The PR does not reference the removed symbol. |

## Safety facts

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| R1 | The PR's early `S_DOESNT_FIT` runs only for `HEAP_RECDES_CONSUME_RAW_BYTES` contexts. The set of those call sites is the same at the old base, at the new base and at the head: `catalog_class.c` 3, `heap_file.c` 1, `heap_file.h` 2, `locator_sr.c` 5. No `+`/`−` line in `95d0fdc4cc..09a34bf50c` mentions the policy. | `heap_oos.cpp:686-691`; `git grep -c` at three revisions and a diff grep (coordinator replay) | 4 |
| R2 | None of the functions behind those call sites changed in `develop`: `xlocator_fetch*`, `xlocator_*fetch_all`, `locator_get_object`, `locator_return_object_assign` and the `catalog_class.c` readers. Their `S_DOESNT_FIT` handling and the delta review's D1–D3 sizing facts therefore still hold. | Per-function md5 comparison (reviewer-heap); hunk list of `locator_sr.c` and `locator.[ch]` (reviewer-locator) | 3 |
| R3 | The inputs to the predicate and to the assert in `heap_oos_build_record` are unchanged in `develop`. That covers `HEAP_GET_CONTEXT`, the `ispeeking` choice for the CONSUME sites, the `keep_recdes_buffer` derivation, `heap_prepare_recdes_copy_area`, the scan-cache area helpers, the OOS stub layout, `heap_oos_parse_inline_ref` and `oos_read_many`. | `heap_file.h` diff (no struct or enum hunk); `oos_file.cpp` diff (only reclaim-intent hunks); function hashes | 3 |
| R4 | The early return fixes no page and takes no latch. `heap_oos_parse_stubs` and `heap_oos_compute_layout` are pure, and the state vectors are freed by RAII. The CBRD-28012 and CBRD-28426 page rules therefore gain no new wait. | Source (both reviewers independently) | 3 |
| R5 | The PR writes no log record, dirties no page and changes no on-disk or protocol format. Recovery, vacuum and HA do not reach `heap_record_replace_oos_oids` with the CONSUME policy. | Source | 3 |
| R6 | The PR's behavior holds at the head: one chain read on a retry, room for the object descriptor, and `S_ERROR` for a stub length that disagrees with its chain. | `ctest -R test_oos_sql` at `5ce783e7e6`: 27/27 passed, `OosSqlVisibleVersion` 8/8 | 4 |

## Confirmed findings

None.

## Minor findings (non-blocking)

1. **Test warning, carried forward and still present.** [`test_oos_sql_visible_version.cpp:567`](https://github.com/CUBRID/cubrid/blob/5ce783e7e6879cba73c064c122ae27ccca658ec6/unit_tests/oos/sql/test_oos_sql_visible_version.cpp#L567) compares `DB_ALIGN (length, MAX_ALIGNMENT)` (`size_t`) with `const int target`, and the `debug_gcc` build reports `-Wsign-compare` (build log line 2254). Casting `DB_ALIGN` to `int`, or declaring `target` as `std::size_t`, removes it. This is the same item as nit 1 of the previous round, not a new request.

The previous round's other two notes stay informational and are not re-raised:
- The `xlocator_fetch_lockset` and `xlocator_fetch_lockhint_classes` sites have no test.
- The `int` rounding in `locator_allocate_copy_area_by_length` overflows near 2 GiB. That is pre-existing.

## Pre-existing issues (not attributable to this PR)

- **`develop` `09a34bf50c` does not compile two OOS unit tests.** `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `unit_tests/oos/test_oos_real_vacuum_server.cpp:1048, 1096, 1431` call `heap_alloc_new_pages` with 5 arguments. Since CBRD-27761 (`f4c1a82107`, #8251, merged 2026-12-02 10:23 KST), it takes a 6th argument, `cubstorage::bestspace *`.
  - The new call at `test_oos_vacuum_server.cpp:1243` came with CBRD-28012 (`db2840352a`, #8841, merged later the same day, 19:19 KST). That makes this a semantic merge conflict between two `develop` PRs.
  - Both files are identical at the base and at the head, and the PR touches neither.
  - It breaks the full unit-test build (`just build-and-install` exits 1) on `develop` itself. It needs its own `develop` fix.
  - Evidence: `build.log` and `build-k0.log`, `FAILED: unit_tests/oos/CMakeFiles/test_oos_vacuum_server.dir/...`, `error: too few arguments to function 'int heap_alloc_new_pages(...)'`.
- **`bin/cub_manager` does not link on this host.** The bundled `cubridmanager/server/external/libevent/linux_64/lib/libevent.a` calls `sysctl`, which this host's glibc does not provide (`undefined reference to 'sysctl'`). That is a host toolchain limit, unrelated to the PR. It stops `cmake --install` at its last subdirectory, after the engine and the unit tests are installed.

## Coverage and verification

Per-path coverage: [pr-8889-rebase-review-coverage.md](pr-8889-rebase-review-coverage.md).

| Path or invariant | Owner | Result |
|---|---|---|
| Incremental diff `d8ddca3888..5ce783e7e6`: is the PR code unchanged? | coordinator | Yes. Range-diff `=` for both commits, and the PR diff is equal apart from line offsets. |
| Shared question: after the rebase, can a caller mishandle the early `S_DOESNT_FIT` in a way the old base did not allow? | reviewer-heap (sonnet), reviewer-locator (opus), independently | Both answered **no** with independent arguments: function-hash and call-site-set invariance (sonnet), and a case-by-case predicate equivalence plus the `DONT_CONSUME` guard on every new `develop` path (opus). |
| `heap_oos.cpp` against the `develop` delta (CBRD-28012, CBRD-27761) | reviewer-heap | Cleared (R1–R4) |
| `locator_sr.c` grow sites and CBRD-28426 reevaluation paths | reviewer-locator | Cleared (R2, R4) |
| Test file compiles and passes on the new base | coordinator | Passed (R6) |
| Recovery / HA | reviewer-locator | Not applicable (R5) |

Checks run by the coordinator. The review checkout `/home/vimkim/gh/cb/CBRD-28550-pr-8889` was clean and reset to `5ce783e7e6` (it tracks `vk/CBRD-28550`). Preset `debug_gcc`.

| Check | Result |
|---|---|
| `just build-and-install` | exit 1, from the two pre-existing failures above. Every engine target and every PR-touched file built. The only warning in the PR files is `-Wsign-compare` at `test_oos_sql_visible_version.cpp:567`. |
| `cmake --build build_preset_debug_gcc -- -k 0` and `cmake --install build_preset_debug_gcc` | Exactly 3 targets failed: `cub_manager` (host link) and the two vacuum-server tests (`develop` break). The install stopped at `cubridmanager`, its last subdirectory. |
| `ctest --no-tests=error -V -R test_oos_sql` | **27/27 passed.** `OosSqlVisibleVersion` passed 8/8: `DoesntFitIsAnsweredBeforeAnyChunkRead`, `ClientFetchOfRowLargerThanCopyAreaReadsChainOnce`, `ClientFetchRetryAreaLeavesRoomForObjectDescriptor`, `StubLengthDisagreeingWithChainFailsOnRetry` and four others. |
| `ctest -R '^test_oos' -E 'test_oos_sql\|vacuum_server\|trigger_threshold'` | 43/49 passed. The 6 failures (`test_oos_real_vacuum_rows`, `_snapshots`, `_latch_timeout`, `_latch_timeout_retry`, `_latch_timeout_shutdown`, `_reclaim_fault`) all run a **stale** `bin/test_oos_real_vacuum_server` left from the previous build, because the `develop` break above stopped it from being rebuilt. Each fails at load with `undefined symbol: _Z20heap_alloc_new_pagesPN9cubthread5entryEP4hfidiP4vpidP13pgbuf_watcher` (the old 5-argument symbol). They are not attributable to the PR. |
| `git grep -c HEAP_RECDES_CONSUME_RAW_BYTES` at `95d0fdc4cc`, `09a34bf50c` and `5ce783e7e6` | Identical (R1) |

Not run:
- CTP regressions. The CI `/run all` for this head is managed separately by `cubrid-pr-flow`.
- The two `develop`-broken vacuum-server unit tests.
- `test_oos_trigger_threshold*`. These are `createdb` shell scripts that the PR does not affect.

## Unverified risks and dropped candidates

- **Unverified risks:** none material.
- **Dropped candidates:**
  - reviewer-locator rejected 3 hypotheses (H1–H3): the CBRD-28426 COPY path reaching the early return, an OOS latch leak on the early return, and the `build_record` assert firing.
  - reviewer-heap rejected 5 hypotheses (§7 of its report).
  - Each was disproven at source level 3 or better. None remains open.

## Budget accounting

- **Mode:** bounded, with no user limit. No hard cap was enforced, and no per-agent usage telemetry was available.
- **Agents:** 2 reviewers, no retries.
  - reviewer-locator (opus): ≈91k tokens, 22 tool uses. Within its ~30 target.
  - reviewer-heap (sonnet): ≈168k tokens, 45 tool uses. Over its ~30 target, spent on function-hash comparisons.
- **Coordinator usage:** not measured.
