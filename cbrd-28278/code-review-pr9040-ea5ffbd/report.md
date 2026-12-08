# Code review: CUBRID/cubrid#9040 (CBRD-28278) at `ea5ffbdf0b` (attempt 2, delta review)

**Goal.** This is attempt 2 of the `cubrid-pr-flow` self-review gate for [CUBRID/cubrid#9040](https://github.com/CUBRID/cubrid/pull/9040), "[CBRD-28278] Reduce OOS latch scope, reclaim stats, and per-row overhead". Attempt 1 reviewed `00bdddbcac` ([report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28278/code-review-pr9040-00bdddb/report.md)) and found no blocking defect, one P3 (F1) and minor items M1–M8. The new commit `ea5ffbdf0b` ("Preserve reclaim error stack, avoid redundant multi-chunk head fix, and tighten tests") responds to them. This round reviews the delta `00bdddbcac..ea5ffbdf0b` first, then rechecks the invariants it touches.

**Most consequential result.** We found **no confirmed defect** at `ea5ffbdf0b`:
- **F1 is fixed.** `oos_stats_flush_header_updates` now runs inside its own error level (`er_stack_push` + `scope_exit er_stack_pop`), so a busy-header `er_clear ()` no longer wipes the caller's error.
  - The new regression test `FailedDeleteKeepsItsErrorWhenOosHeaderIsBusy` passes at head.
  - The same test binary, run against the previous head's library, fails with `rc=-2`, `er_errid=0` (L4 before/after).
- **M2 is fixed without weakening reclaim safety.** `oos_delete_chain` now starts the chain walk from the head header it (or the batch) already verified, instead of re-fixing the head.
  - Two independent analyses found it cannot delete another chain's chunk, report `RECLAIMED` for nothing of its own, or break the postpone rerun: the opus reviewer and the coordinator (written before reading the reviewer).
  - Chunk records are immutable, identity stamps are unique per slot occupant, and every delete re-proves the stamp under a WRITE latch.
- **Prior minor items:**
  - M1, M3, M5, M6 and M7 are resolved.
  - M4 is resolved for "memo hit versus recompute".
- **Execution.** The full configured ctest suite passes at the pinned head (82/82). `oos_file.cpp` also compiles cleanly with release flags (`-O2 -DNDEBUG -Wall -Wextra -Werror`) in SA and SERVER mode.

The remaining items are non-blocking test-strength, hardening and documentation suggestions (N1–N5, M8).

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Blocking count | 0 |
| Prior findings | F1 (P3) fixed and verified at L4; M1–M7 resolved or partly resolved (table below); M8 unchanged (diagnostics note) |
| Minor (non-blocking) items | N1–N5 plus M8 below |
| Follow-up review required | **No.** No unresolved data-loss, concurrency or recovery risk remains. The new seeded walk is covered by two independent source arguments and by the reclaim tests. |
| Coverage | Complete for the delta. Files outside the delta are unchanged since `00bdddbcac` and keep their attempt-1 coverage. |

## Pinned snapshot

- Repository `CUBRID/cubrid`, PR #9040 (Draft, author `vimkim`), head `CBRD-28278` → `develop`.
- base `fbe655f64acfc41e3eab17456bb800b86f8398d9` (unchanged since attempt 1)
- head `ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`
- merge base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
- previous reviewed head `00bdddbcacdda69da8f566e5176abf3104e8acd6`
- Full PR: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`, 17 files, patch sha256 `2ce3b1bdebfb6d6b5ce88bb74d797d31b71ca986ed9b39e903233af7ad3ef579`.
- Delta: `git diff 00bdddbcacdda69da8f566e5176abf3104e8acd6 ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`, 8 files, +341/−132, sha256 `39bbd10a4b8b45251c6efabad96a80fbe51675f1050286b5679c979c5ddee413`. Files:
  - `src/base/object_representation_sr.c`
  - `src/storage/heap_file.h`
  - `src/storage/heap_oos.cpp`
  - `src/storage/oos_file.cpp`
  - `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp`
  - `unit_tests/oos/test_oos_delete_server.cpp`
  - `unit_tests/oos/test_oos_reclaim.cpp`
  - `unit_tests/oos/test_oos_server.cpp`
- **Base drift.** Unchanged from attempt 1: the base is 15 commits past the merge base, and CBRD-28399 also touches `heap_file.c`. The delta does not touch `heap_file.c`. The develop tip has since moved to `ce346033`; the PR base remains `fbe655f6`.
- The PR base and head were rechecked immediately before publication and were unchanged.

## Status of prior findings

| ID | Prior item | Status at `ea5ffbdf0b` | Evidence |
|---|---|---|---|
| F1 (P3) | Deferred header flush `er_clear ()` wiped a failing `oos_delete`'s error | **Fixed.** Push/pop wraps the whole flush (`oos_file.cpp:1111-1116`); `oos_stats_add_bestspace` inside `oos_stats_record_delete` is also wrapped (`:1160-1162`), which additionally protects `ER_INTERRUPTED` and fail-stop errors from an OOM in that hint. Both flush callers (owned `:3812`, batch `:4535`) are covered. | L4: `evidence/f1-regression-before-after.txt` (new test fails against the old library with `stacked=0, rc=-2`, then SIGTRAP; passes at head). L3: both reviewers. |
| M1 | PR text for claim #4 | **Resolved.** The PR body now says the first loop keeps `pr_data_writeval_disk_size` and only the candidate loop recomputes sizes, and the change is the removed per-row vector. | PR body, section 4 |
| M2 | Extra head-page WRITE fixes for multi-chunk chains | **Resolved.** `known_head_header` seeds `oos_collect_chain_prefix` from the verified head (`:3605-3627`); `delete_ref` passes the header it verified (`:4577-4578`, `:4606-4607`); `oos_delete` reuses its own WRITE probe (`:3880`). The FI path still walks unseeded (`:4541-4546`, `:3819`). Not re-measured. | L3: reviewer reclaim-delta §2, `evidence/coordinator-q1.md` |
| M3 | Same-page loop and held-page STAMP_MISMATCH untested | **Resolved.** `ForgedSamePageChainsAreReclaimedTailFirstAndTheRerunFinishes` reaches the `next_same_page` branch and the rerun; `BatchStaleStampOnTheHeldPageDeletesNothingTheStampDoesNotName` hits STAMP_MISMATCH on a live slot of the held page. | L4: ctest pass; L3 trace: reviewer tests-systems §3 |
| M4 | Memo test could not tell hit from recompute | **Resolved for hit versus recompute** (both gate fields are mutated and the hit answer is asserted). A real older-representation record is still only simulated by `repr_id + 1` (N3). | L4 pass; L3 |
| M5 | Dead code | **Resolved.** The `or_get_old_representation` block and the direct header-update branch are removed; the `oos_delete_chain` doc comment moved above its definition. Removal is behavior-neutral: the only reader of `has_oos_force_outline` (`heap_oos.cpp:151`) uses the current representation, and the pending list was never NULL. | L3 |
| M6 | Test hygiene | **Resolved.** `scope_exit` drops for `t_wide16` and `t_oos_forced`; `lookup_result` now outlives the worker in `FindVfidWithCreate…`. | L3; L4 pass |
| M7 | Memo not bound to representation generation | **Resolved by comments** (`heap_file.h`, `heap_oos.cpp`). See the nuance in N4. | L3 |
| M8 | Diagnostics notes | Unchanged; informational only. | — |

## Confirmed findings

None.

## Minor, non-blocking items

| ID | Item | Source |
|---|---|---|
| N1 | **The F1 regression test does not assert its own precondition.** It relies on the head and tail chunks being on different pages, so the tail delete leaves a pending header update. If a layout change put both on one page, the flush would return early and the test would pass without the fix. Suggested: `ASSERT_NE (head_header.next_chunk_oid.pageid, ref.head_oid.pageid)` after `peek_oos_header`. The layout holds today: the test failed against the old library. | tests-systems C1 |
| N2 | **The seeded walk checks `chunk_index == 0` only in debug.** `assert (known_head_header->chunk_index == 0)` (`oos_file.cpp:3607`) compiles out in release. All three callers check the index before passing a header (`:3838`, `:4565`, `:4595`), so this is unreachable today. A future caller passing a continuation tail would get `RECLAIMED` instead of `ER_HEAP_OOS_CORRUPTED_RECORD`. Optional: a release-mode rejection or a documented precondition. | reclaim-delta H1 |
| N3 | **The memo test simulates an older representation with `repr_id + 1`.** It does not insert a record with a real older representation. | tests-systems |
| N4 | **Comment nuance for M7.** The resets at `locator_sr.c:7675` and `:8504` reset the root-class scan cache passed to the class-record update. The invalidation that matters for an instance scan cache comes from `heap_scancache_start/reset_modify/quick_start/quick_end/switch_class`. The new comments are literally true but can be over-read as sufficient. | tests-systems |
| N5 | **Untested branches (no defect).** The following are covered only by source arguments:<br>- a concurrent reclaimer of the same chain that deletes the chain between the header read and the walk;<br>- a STAMP_MISMATCH on the same page inside the `oos_delete_chain` loop;<br>- a multi-chunk head on the batch's held page, which requires a forged chain.<br>Also, the batch destructor does not flush pending header `best[]` updates on error or interrupt exits. That is a non-logged hint, so it is acceptable. | reclaim-delta, tests-systems |
| M8 | Unchanged diagnostics notes from attempt 1. | attempt 1 |

Static check (`evidence/static-check.md`):
- cppcheck: 0 new.
- clang-tidy: 1, the same intentional empty `catch (std::bad_alloc &)` for a non-logged hint (`oos_file.cpp:1181`).
- Complexity: `oos_delete_chain` CCN is now 37 (attempt 1: 36). `oos_stats_record_delete` dropped from CCN 14 to 10.

## Safety facts and effects outside the diff

| Behavior changed | Consumers | Safety fact | Evidence |
|---|---|---|---|
| The flush and `record_delete` now discard errors set inside them | `oos_delete_chain` owned flush; batch `flush_header_updates`, called from `oos_rv_reclaim_on_postpone` and `oos_reclaim_notified_chains` | `er_stack_push` creates a new top level; `er_clear` and `er_set` act on the top; `er_stack_pop` destroys only the top (`error_context.cpp:278-302`, `error_manager.c:2269-2311`). Both functions are `void` and no caller reads `er_errid ()` after them. | L3 (two reviewers); L4 regression test |
| The chain walk starts from a header read under a released latch | `oos_delete` (postpone single ref, vacuum), `oos_reclaim_batch_context::delete_ref` (postpone batch, vacuum notified chains), postpone rerun | S1: a chunk record is immutable once inserted (written tail-first, no `spage_update`; the recovery insert restores the exact image). S2: identity stamps are unique per slot occupant (CBRD-26950, `oos_file.cpp:2626-2642`). S3: the delete phase re-proves every stamp under WRITE (`:3937`, `:3952`). S4: the outcome is the head's own probe (`:4002`). So every reachable new schedule maps to a reachable old one. | L3 from reclaim-delta (opus) and the coordinator, independently; L4 for the non-concurrent paths via the reclaim suites |
| `max_chunks` cycle bound | corrupted chains | Same formula on the same head field (`:3609` vs `:3660`). The head's own size check could never fire (`0 >= 2`). | L3 |
| `has_oos_force_outline` no longer set for old representations | `heap_oos_needs_record_preparation` | It reads only the current representation (`heap_classrepr_get (..., NULL_REPRID, ...)`), and the old representation never had `oos_storage` set. | L3 |
| Recovery and HA | Log records | The delta adds or changes no log record type or payload. Delete order and redo-only records are unchanged. | L2 |

## Coverage and verification

See `coverage.md`. Checks run at `ea5ffbdf0b1ffd2d2d133c738743227f160bd1b1`:

| Check | Command | Result | Artifact |
|---|---|---|---|
| Build (`debug_gcc`) | `direnv exec . just build` | pass (exit 0, `Build completed successfully!`) | local run directory (raw log) |
| Install | `just install` was deferred twice with exit 75. Its idle check found a `cub_master` (PID 3231274, started 16:49) left over from attempt-1 testing in this worktree's own install. The third try, `direnv exec . just build-and-install --stop-runtime`, stopped it and installed (exit 0). | pass on the third try | `evidence/ctest-summary.txt` (raw install logs stay in the local run directory) |
| ctest (full configured suite) | `direnv exec . just ctest` | **82/82 pass**, 374.30 s | `evidence/ctest-summary.txt` |
| ctest against a stale install (invalid as head evidence) | Same command while the install still held the `00bdddbc` `libcubrid`. `LD_LIBRARY_PATH` takes precedence over the test's RUNPATH. | 81/82; `test_oos_delete_server` fails F1 (`stacked=0, rc=-2`, SIGTRAP). Used only as the before half of the F1 replay. | `evidence/f1-regression-before-after.txt`, `evidence/ctest-summary.txt` |
| Release-flag compile of `oos_file.cpp` | The `compile_commands.json` entries with release CXX flags (`-O2 -DNDEBUG -Wall -Werror -Wextra …`, as in `CMakeLists.txt:643-644`), GCC 11.5.0, SA and SERVER mode | exit 0 for both | `evidence/release-werror-oos_file.log` |
| Static check | `cubrid-static-check e228a2a9d0 ea5ffbdf0b` | 0 cppcheck; 1 clang-tidy (intentional); complexity table | `evidence/static-check.md` |
| TC rules check | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9040 --base origin/develop --fetch` | PASS, 0 TC files | `evidence/tc-rules-check-cubrid-testcases.txt` |
| TC rules check (private-ex) | `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 9040 --base origin/develop --fetch` | PASS, 0 TC files (1 warning: no sql rulebook on that base) | `evidence/tc-rules-check-private-ex.txt` |

Shared challenge Q1 asked whether the seeded walk is safe under a concurrent reclaimer with slot reuse, the head-fix-timeout fault injection, a crash, or a corrupted chain. Two seats answered it independently:
- reclaim-delta (opus), in `reviewer-reclaim-delta/report.md` §2.
- the coordinator (parent model), in `evidence/coordinator-q1.md`, written before reading the reviewer.

Both concluded there is no defect, by the same safety facts. No second *reviewer* model was assigned to Q1, so model diversity is reduced.

Not covered:
- a full release build and test run (only `oos_file.cpp` was compiled with release flags);
- a build of the merged tree with the current base;
- an executed interleaving of a concurrent same-chain reclaimer between the header read and the walk (source argument only);
- re-measurement of the performance claims, including M2's saved fixes.

### Linked TC PRs

| TC PR | Head | Changed files | Checker | Judgment |
|---|---|---|---|---|
| [CUBRID/cubrid-testcases#4841](https://github.com/CUBRID/cubrid-testcases/pull/4841) (`tc/pr-9040`, draft) | `19c2cdc610` | 0 | PASS | No TC content, so labels, Coverage lines, bug path, placement, file split, premises and known wrong results have nothing to judge. No rulebook breach. Rulebook read: `sql/AGENTS.md`, `sql/rules/test-perspectives.md`, `sql/rules/writing-rules.md` (origin/develop). |
| [CUBRID/cubrid-testcases-private-ex#5570](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5570) (`tc/pr-9040`, draft) | `8d1eec8644` | 0 | PASS (warning: the checker follows the sql rulebook, which this repo lacks) | No TC content. No rulebook breach. Rulebook read: `shell/AGENTS.md`, `shell/rules/*.md` (origin/develop). |

The engine change is covered by the 82 configured unit tests, which include the new regression tests, and needs no SQL or shell TC. Per personal policy both draft TC PRs stay open until the `/cubrid-pr-merge` handoff.

## Unverified risks and dropped candidates

- **Dropped: tests-systems C2.** The candidate was a possible release `-Wmaybe-uninitialized` on `probed_head_header`. It was disproved by the release-flag compile (exit 0, GCC 11.5.0). Other compilers were not tested.
- **Downgraded: reclaim-delta H1.** It is unreachable today, so it is kept as minor item N2.
- **Downgraded: tests-systems C1.** It concerns test strength and is not a source defect, so it is kept as minor item N1.
- **Rejected hypotheses** (reviewer reports have details):
  - pop discarding the caller's level;
  - unbalanced push on early return;
  - a stale seed deleting a reused slot;
  - `RECLAIMED` reported without this call's own head delete;
  - a weaker cycle bound;
  - a rerun unable to finish;
  - lifetime of `&header` and `hdr_updates`;
  - noexcept guards;
  - a test deadlock on the conditional header fix.
- Pre-existing issues: none new.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded (no absolute budget from the user). **No hard cap was enforced**; targets were prompt-level (~40 tool calls each). |
| Agents | 2 reviewers: reclaim-delta (opus), tests-systems (sonnet). No retries or continuations. |
| Measured usage | Subagent token totals reported by the harness: reclaim-delta 111,769 (18 tool uses); tests-systems 245,735 (69 tool uses). The sonnet reviewer exceeded its tool-call target (it reported about 45; the harness counted 69). Coordinator usage: unknown. |
| Coordinator verification | Build, three install attempts, three ctest runs (two invalidated by the stale install), release-flag compile, static check, two TC checks, Q1 second seat. |
| Optional 5%/10% allowance targets | Unverifiable (allowance unknown). |

## Approval

No formal approval was submitted. The authenticated GitHub account (`vimkim`) is the PR author, and the clean-review approval requires a reviewer other than the author.

## Artifacts

- Reviewer reports: `reviewer-reclaim-delta/report.md`, `reviewer-tests-systems/report.md`
- Manifest: `manifest.md`; coverage: `coverage.md`
- Evidence: `evidence/`, which holds `f1-regression-before-after.txt`, `coordinator-q1.md`, `ctest-summary.txt`, `release-werror-oos_file.log`, `static-check.md` and `tc-rules-check-*.txt`. Raw build, install and ctest logs stay in the local run directory `~/.local/state/cubrid-code-review/runs/pr-9040-ea5ffbdf0b-a2/`.
- Previous round: [attempt 1 report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28278/code-review-pr9040-00bdddb/report.md)
