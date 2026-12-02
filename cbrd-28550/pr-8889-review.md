# PR #8889 review: read OOS chunks once when a client fetch retries (CBRD-28550)

**Goal:** self-review gate (`cubrid-pr-flow`, attempt 1) for [CUBRID/cubrid#8889](https://github.com/CUBRID/cubrid/pull/8889), pinned to head `475cec71b2`.

**Result:** no confirmed defect. The new early `S_DOESNT_FIT` decision is exactly equivalent to the old one. Two independent executed truth tables show this, and the expanded bytes and announced size are unchanged. Every caller that can receive the earlier `S_DOESNT_FIT` already grows its area and retries. The read path writes no log and changes no protocol or on-disk format. One non-blocking, pre-existing observation remains (O-1): the chain can still be read twice in a narrow copy-area size window.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Findings:** P0 0, P1 0, P2 0, P3 0 confirmed. One non-blocking P3-level observation (O-1), source-only and pre-existing, listed under minor findings.
- **Follow-up review required:** no. The applicable coverage is complete and no material unverified risk remains. O-1 is performance-only, the change does not introduce it, and the change reduces it (3 reads to 2).

## Snapshot

| Item | Value |
|---|---|
| Repository | CUBRID/cubrid, PR #8889 (`vimkim:CBRD-28550` → `develop`), draft |
| Base (`develop`) | `7249e2e4b4f41bb097d56529e5eadab95ef66cdd` |
| Head | `475cec71b21c883a220487aa6e1f12c5231b8695` |
| Merge base | `95d0fdc4ccc8896717d4ef21d7399a975ab01d36` |
| Comparison | `git diff 95d0fdc4ccc8896717d4ef21d7399a975ab01d36 475cec71b21c883a220487aa6e1f12c5231b8695` |
| Patch SHA-256 | `85adc00233b8da08864688ea832e591ba7f2559b3d5348109536babf29b49701` |
| Changed paths | `src/storage/heap_oos.cpp` (M, +86/−28), `unit_tests/oos/sql/test_oos_sql_visible_version.cpp` (M, +140/−0); no renames, deletions, submodules, or binaries |
| Review date | 2026-12-02 |

## What changed

Before the change, [`heap_record_replace_oos_oids ()`](https://github.com/CUBRID/cubrid/blob/475cec71b21c883a220487aa6e1f12c5231b8695/src/storage/heap_oos.cpp#L684-L754) read every OOS chunk (`oos_read_many`) before `heap_oos_build_record ()` decided whether the expanded record fit. A caller with too small a COPY area got `S_DOESNT_FIT`, grew its area and retried, so the chain was read twice.

The head splits stub parsing from chunk reading:

1. `heap_oos_parse_vot` (unchanged).
2. `heap_oos_parse_stubs`: chain reference and full length from each inline stub, no chunk read.
3. `heap_oos_compute_layout`: `new_length` from the stub lengths.
4. `heap_oos_expansion_doesnt_fit`: when true, set `rec->length = -new_length` and return `S_DOESNT_FIT`.
5. `heap_oos_read_values` (`oos_read_many`), then `heap_oos_build_record`, which now only asserts the fit predicate.

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence | Level |
|---|---|---|---|---|
| S1 | `heap_oos_expansion_doesnt_fit` returns true exactly when the base's two branches in `heap_oos_build_record` returned `S_DOESNT_FIT`, over every `ispeeking` (bool) × scan cache NULL/non-NULL × `keep_recdes_buffer` × area_size vs new_length combination | both | Two independent probes that transcribe the base and head predicates: 24/24 and 360/360 combinations, 0 mismatches. The coordinator reran the first. | 4 (on transcribed logic) + 3 (source match) |
| S2 | The announced size equals the size the retry needs and the bytes it produces. The base summed `oos_payloads[i].size()`, which it resized to the stub's `oos_len`. The head sums `oos_lengths[i]`, the same `oos_len`. A successful read guarantees payload size == stub length, because `oos_check_head_header` (`oos_file.cpp:2882`) rejects a length mismatch. | systems-storage | Source argument. Executed: the unit test `DoesntFitIsAnsweredBeforeAnyChunkRead` asserts `-record.length == reference.size()` and byte equality with a scan-cache-area expansion (passed). | 4 |
| S3 | Every caller that can get `S_DOESNT_FIT` from the expansion grows and retries or resumes; none treats it as terminal. CONSUME_RAW_BYTES callers: `locator_sr.c:2482` (`xlocator_fetch`, lockset, lockhint), `:3071` (`xlocator_fetch_all`), `:14517`/`:14533` (`xlocator_lock_and_fetch_all`). `locator_sr.c:3655` (PEEK + scan cache) and `catalog_class.c:4012/4178/4505` (data NULL + scan cache) cannot receive it. | both | Independent caller enumerations agree | 3 |
| S4 | A retry re-fetches the heap record under the same snapshot or row lock and re-parses the stubs, so deferring the chunk read does not widen any visibility or vacuum window. Vacuum reclaims only below the global oldest-visible MVCCID (`vacuum.c:3417`, `:1847`). | concurrency-recovery-ha | Schedules A (MVCC update + vacuum), B (locked fetch), C (dirty fetch + abort) | 3 |
| S5 | Latch order is unchanged: the heap page is latched, then OOS pages are read-fixed in `oos_read_many`. On the `S_DOESNT_FIT` path no OOS page is fixed, so the heap latch is held for less time. | both | Source (`heap_file.c:7833`, `:7855`, `:29414`; `oos_file.cpp:3056`) | 2–3 |
| S6 | No recovery or HA effect: a read-only path with no log, page-write, spage or sysop call. `S_DOESNT_FIT` never reaches a client; `locator_cl.c` and `src/communication/` have no consumer. | concurrency-recovery-ha | grep plus source | 2–3 |

**Documented behavior change (accepted):** for a row that does not fit, a corrupted or stale chain is now reported on the retry instead of the first attempt. Both reviewers traced this. The error is deferred, not lost, and the end state matches the base for every consumer, including the `quit_on_errors` and `nfailed_instance_locks` paths. Packing loops may return already-packed rows before reporting the error on the next call, which is the same final outcome. Peak memory for a corrupt stub claiming a huge length is no higher than the base's, which allocated `oos_payloads` of the same size before failing.

## Confirmed findings

None.

## Minor findings (non-blocking)

**O-1 (P3-level, pre-existing, source-only): "read once" still fails in a narrow copy-area size window.** Both reviewers found this independently, and the coordinator checked the source.

- **Path.** After the heap-level expansion succeeds, [`locator_return_object_assign`](https://github.com/CUBRID/cubrid/blob/475cec71b21c883a220487aa6e1f12c5231b8695/src/transaction/locator_sr.c#L2333-L2338) can still return `S_DOESNT_FIT` when `area_size < DB_ALIGN (len, MAX_ALIGNMENT) + sizeof (LC_COPYAREA_ONEOBJ)`. It leaves `recdes.length` positive, so [`xlocator_fetch`](https://github.com/CUBRID/cubrid/blob/475cec71b21c883a220487aa6e1f12c5231b8695/src/transaction/locator_sr.c#L2737-L2745) grows the area by `DB_PAGESIZE` and reads the chain again.
- **Trigger.** The OOS retry sizes the area as `DB_ALIGN (-len) + sizeof (*mobjs)`, rounded up to the network page size. That leaves no room for the per-object descriptor when the aligned size lands within about `sizeof (LC_COPYAREA_ONEOBJ)` bytes below a page multiple, roughly 0.3% of row sizes at a 16K page.
- **Attribution.** This is not introduced by the change: the base read the chain 3 times in that window, the head reads it 2 times.
- **Impact.** One extra chain read; the returned bytes are correct.
- **Optional direction.** Include `sizeof (LC_COPYAREA_ONEOBJ)` in the OOS retry size in `xlocator_fetch` (and the lockset paths), or note the limit in the PR description.
- **Evidence and next check.** Level 3, not executed. The cheapest check is a `db_get` of a row whose expanded length puts `ALIGN8(L) + sizeof (LC_COPYAREA_MANYOBJS)` inside that window, with the `read_many_calls` counter.

Other notes (no action needed):

- No unit test covers a corrupted chain behind the early `S_DOESNT_FIT` (`S_DOESNT_FIT` then `S_ERROR` on retry). Adding one is optional.
- In `ExpandRetryPreservesCallerBufferAndStoredReference`, the exhausted-area (`area_size` 0) call returns `S_DOESNT_FIT` from `spage_get_record` rather than from the OOS expansion. The zero-read assertion still holds, because the first call takes the new early path.

## Coverage and verification

Coverage table: [`pr-8889-review-coverage.md`](pr-8889-review-coverage.md). All changed paths and identified boundaries have owners and terminal results. Recovery and HA are not applicable, for the code-based reasons in S6.

Shared challenge questions (fit-decision equivalence; `S_DOESNT_FIT` consumer safety) were assigned to both reviewers, systems-storage (opus) and concurrency-recovery-ha (sonnet). They investigated independently and agreed, and both found O-1.

Checks run by the coordinator, on worktree `CBRD-28550-pr-8889` at the pinned head, preset `debug_gcc`:

| Check | Result |
|---|---|
| `just configure-build` (`debug_gcc`, GCC, ccache) | passed, 1791/1791 targets; no warning in either changed file |
| `astyle` with the `.github/workflows/codestyle.sh` options on both changed `.cpp` files | 0-line diff |
| `ctest --no-tests=error -V -R test_oos_sql_visible_version` (with `oos_setup_db`/`oos_cleanup_db` fixtures, scratch installation) | 3/3 passed. The binary ran 6 tests, all `OK`, including the new `DoesntFitIsAnsweredBeforeAnyChunkRead` and `ClientFetchOfRowLargerThanCopyAreaReadsChainOnce` |
| `ctest --no-tests=error -R test_oos_sql` (all OOS SQL unit tests) | passed, 27/27 (including fixtures), 63 s |
| Reran the reviewer truth-table probe | `mismatches=0` |

Not run:

- The new tests at the base revision. The author reports that they fail there; the counter assertions make that expected, but it was not replayed.
- CTP SQL or shell regressions. The author reports `sql/_36_guava/cbrd_26659` (28) and 6 OOS shell cases passing; the CI `/run all` is in flight separately under `cubrid-pr-flow`.
- `cubrid-static-check`.
- No concurrent interleaving was executed. S4 rests on a source argument, and the change adds no new shared state.

## Dropped candidates

| Reviewer | Rejected hypotheses | Disposition |
|---|---|---|
| systems-storage | size mismatch on retry; release NULL `scan_cache` dereference after the guard moved to an assert; payload length ≠ stub length; latch inversion; caller masks corruption; infinite retry | all disproven (level 3–4) |
| concurrency-recovery-ha | vacuum reclaims a visible chain; latch order change; different bytes; infinite retry; lost error; packing loop skips or duplicates a row; logging or WAL; HA, protocol or format; PEEK/NULL semantics shift; dirty-read race worsened | all disproven (level 2–4) |

The two reviewers' O-1 candidates (SS-1 and F1) are deduplicated into O-1. SS-2, error deferral on a corrupt chain, is covered by the accepted behavior change above.

## Budget accounting

- **Mode:** bounded (no user absolute budget). No hard cap was enforced.
- **Agents:** 2 reviewers with combined roles for a ~100-line single-function change; no retries or continuation agents.
- **Measured usage from the subagent telemetry:** systems-storage ≈ 119k tokens / 29 tool calls; concurrency-recovery-ha ≈ 167k tokens / 47 tool calls.
- **Coordinator usage:** not measured.
- **Targets:** systems-storage met its ~30–40 tool-call target. Concurrency-recovery-ha exceeded it slightly (47 calls).

## Artifacts

The reviewer reports, truth-table probes, and build and test logs are kept in the reviewer's local run directory (`pr-8889-475cec71b2`). The essential evidence from them is summarized above.
