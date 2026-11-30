# Code review: CUBRID PR #8843 (CBRD-28277) — OOS final-review small fixes

**Goal.** This is the self-review gate for [CUBRID/cubrid#8843](https://github.com/CUBRID/cubrid/pull/8843), "[CBRD-28277] Fix small defects from the OOS final review". The review looks for defects that the five fixes introduce or expose.

**Result.** The review found **no confirmed defect**, and nothing blocks the merge. Every changed path received full planned coverage. The OOS unit suite passes at the pinned head (73/73), including the new test. The `locator_update_index` change fixes a real defect in the base: on some error exits, the base passed a stack address or a pointer into `old_attrinfo` to `pr_free_ext_value`. Three non-blocking suggestions and three pre-existing defects are listed below.

| Item | Value |
|---|---|
| Repository / PR | CUBRID/cubrid #8843 (draft, author vimkim, head `vimkim/cubrid:CBRD-28277` → `develop`) |
| Comparison | `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2` |
| base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| head SHA | `cfa352de6d9ab4e7220ff5713c34fd4bbd8202a2` |
| merge-base SHA | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (same as base) |
| Patch SHA-256 | `310f1af38bad91d723d42e2d04dc357b32b9a44d206e99549636c6571ab32bb0` |
| Changed paths | 7 files, +91/−20, all modified; no renames, binaries or submodules |
| Snapshot date | 2026-11-30 |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`
- **Follow-up review required:** **no**. No material unverified risk remains. The open items are a non-blocking suggestion about how corruption is handled, two optional hardening and test ideas, and three pre-existing defects that belong in separate tickets.

## Confirmed findings

None.

## Non-blocking suggestions (P3-level, source-only, not counted as confirmed)

1. **S-1: a corrupted OOS slot now causes a fail-stop instead of being skipped silently.** Source: `src/storage/oos_file.cpp:3424-3429` (`oos_is_slot_empty`) and the fall-through to `spage_get_record` at `oos_file.cpp:3470-3478`.
   - **Trigger:** an in-range OOS slot that has a live `record_type` and a corrupt `offset_to_record` (0, smaller than the header, or past the slot array). No normal writer produces this state, so it takes on-disk or in-memory corruption to reach it.
   - **Base behavior:** `spage_get_record` returned `S_DOESNT_EXIST`, so the chunk was treated as already gone. The chain leaked silently.
   - **Head behavior:** `spage_get_record` fails with `ER_SP_UNKNOWN_SLOTID`. That error code is not in the permanent-error allow-list of `oos_reclaim_skip_if_permanent` (`oos_file.cpp:4109`, which accepts only `ER_HEAP_OOS_CORRUPTED_RECORD` and `ER_HEAP_OOS_INVALID_ARGUMENT`). The committed reclaim therefore fail-stops, and the restart rerun hits the same slot and fail-stops again. The comment on that function names exactly this loop as the outcome to avoid: "the database never opens".
   - **Suggested direction:** in `oos_fix_expected_chunk`, map a `spage_get_record` failure on a slot that `oos_is_slot_empty` reports as occupied to `ER_HEAP_OOS_CORRUPTED_RECORD`. The existing report-and-skip path then handles it.
   - **Evidence:** level 3, from R1 and R3 independently, plus a coordinator read of `oos_reclaim_skip_if_permanent`. Not executed, because a repro needs a hand-corrupted slot.
2. **S-2: assert the invariant behind the new probe.** The new predicate matches the base result only because "an in-range slot with an EMPTY offset always has type `REC_DELETED_WILL_REUSE`/`REC_MARKDELETED`" on an ANCHORED OOS page. `slotted_page.c:1019-1021` asserts this inside slotted-page code, but `oos_is_slot_empty` does not. An optional `assert` would catch a future violation of this invariant (for example an in-range `REC_UNKNOWN` slot) at the OOS call site.
3. **S-3: test gaps (optional).** `EmptySlotProbeLeavesTheErrorLogClean` covers only the empty head slot of a single-chunk chain. It does not cover an empty continuation slot or an out-of-range slotid. The new `ER_REPL_ERROR` branch in `repl_log_insert_internal` has no test. Exercising it needs a release build, because the `assert (false)` placed before it fires in debug builds.

## Safety facts and effects outside the diff

| # | Behavior changed / consumer | Fact that makes it safe | Owner | Evidence |
|---|---|---|---|---|
| F1 | Empty-slot classification in `oos_fix_expected_chunk` and `oos_chunk_exists`. Consumers: `oos_collect_chain_prefix`, `oos_delete_chain`, `oos_rv_reclaim_on_postpone` (ADR-0008 postpone), and the `RVOOS_NOTIFY_VACUUM` reclaimer | For every slot state reachable on a consistent ANCHORED OOS page, `oos_is_slot_empty` is true exactly when the base `spage_get_record` returned `S_DOESNT_EXIST`. Every setter of `REC_DELETED_WILL_REUSE`/`REC_MARKDELETED` sets the offset to EMPTY in the same latched step (`slotted_page.c` `spage_delete` 2095-2100, `spage_insert_for_recovery` 1970-1972, `spage_mark_deleted_slot_as_reusable` 4014-4032). Live types always get a non-zero offset (`spage_find_empty_slot_at` 1692). `spage_get_slot` range-checks before it reads (`slotted_page.c:4800-4803`). The two reviewers agreed independently. | R1 (opus), R3 (sonnet) | 3; the type-7 (deleted) case also has level 4 from the ctest below |
| F2 | Reclaim rerun after a crash cannot take a reused slot as its own chunk | An occupied slot still goes through `spage_get_record` and the identity-stamp comparison (`oos_file.cpp:3486-3493`). The write-latch re-probe in the delete loop (`:3664`) is unchanged. | R1, R3 | 3 |
| F3 | No new race window | `spage_get_slot` and `spage_get_record` run under the same page latch, with no unfix between them (`oos_file.cpp:3451-3496`, `:3760-3787`). | R3 | 2 |
| F4 | Removal of `er_clear()` in the empty branch | The head path sets no error there. As a side effect, `oos_chunk_exists` no longer returns `NO_ERROR` with `ER_SP_UNKNOWN_SLOTID` still set. `oos_chunk_exists` has no production caller; only unit tests call it. | R1, R3 | 2 (and 4 via `er_errid()` check in new test) |
| F5 | `repl_log_insert_internal` returns an error early when the OOS LSA queue is empty | `tdes->cur_repl_record++` comes after the new `return` (`replication.c:522`), so the failed slot is never counted, and every reader loops `< cur_repl_record`. In this call `repl_data` is either a fresh `malloc` (`LOG_REPLICATION_DATA`) or NULL (other types), so `free_and_init` cannot double-free a stale pointer. `class_name` is a local that is never stored in the record. All four callers in `locator_sr.c` propagate the error with `goto error`. | R2 (sonnet), coordinator re-read | 3 |
| F6 | The empty-queue branch is reachable only through an invariant violation | The LSA push and the OOS item emission use the same `!LOG_CHECK_LOG_APPLIER && log_does_allow_replication()` predicate. Both containers are cleared per logical record (`heap_oos.cpp:902-903`) and swapped together on the FK path (`locator_sr.c:11179-11205`). | R2 | 3 |
| F7 | `locator_update_index` releases `repl_old_key` on `error:` | `free_old_key` is true only when `repl_old_key` came from `pr_make_ext_value` (`:11223-11224`). The `heap_attrvalue_get_key` assignment (`:11247`) runs only while `repl_old_key == NULL`. The label clears `&old_dbvalue` in two branches, and the two cannot both fire: `old_key` is never `&old_dbvalue` after the loop. `pr_clear_value` is idempotent in any case. The release happens before `heap_attrinfo_end`. `free_old_key` is declared before the first `goto`. The two reviewers agreed independently on the path table. | R2, R3 | 3 |
| F8 | VOT asserts in `heap_file.c` and `load_object.c` | Every writer keeps variable offsets 4-aligned. The heap writer already asserts absolute 4-byte alignment after each write (`heap_file.c:15404`, from #7990), and `header_size` is 8, 16 or 24. In loaddb, every variable type's disk size is padded to `INT_ALIGNMENT`, and `fixed_size` is `DB_ATT_ALIGN`ed. Readers already mask these bits with `OR_GET_VAR_OFFSET`. The asserts add no failure on valid data. | R1 | 3 |
| F9 | Removal of `thread_entry.hpp` member `m_skip_end_resource_tracks_in_recycle` | No reference anywhere in the tree (grep exit 1). At base, the declaration was the only occurrence, with no initializer. The class is internal and compiled in one build. The build succeeded. | R1, R2, coordinator build | 4 (build) |

Cleared by execution: F1 (type-7 case), F4 and F9. The remaining facts rest on complete source arguments (level 3) under the stated conditions. None of them is a material unproven safety fact.

## Coverage and verification

See [`code-review-coverage.md`](code-review-coverage.md). Summary:

| Path | Reviewer(s) | Result |
|---|---|---|
| `src/storage/oos_file.cpp` | R1 primary, R3 shared Q1 | complete, no defect; S-1, S-2 |
| `unit_tests/oos/test_oos_eager_diagnostics.cpp` | R1, coordinator ctest | complete; test passes; S-3 |
| `src/storage/heap_file.c`, `src/loaddb/load_object.c` | R1 | complete, no defect |
| `src/thread/thread_entry.hpp` | R1, R2, coordinator build | complete, no defect |
| `src/transaction/locator_sr.c` | R2 primary, R3 shared Q2 | complete, no defect; fixes base invalid free |
| `src/transaction/replication.c` | R2, coordinator re-read | complete, no defect |

**Shared challenge questions.** Each question went to two reviewers, who answered independently.
- **Q1** (empty-slot equivalence): R1 on opus, R3 on sonnet. Both found the new predicate equivalent on every reachable state, and both identified the same corruption-only divergence (S-1).
- **Q2** (`repl_old_key` ownership on error): R2 on sonnet, R3 on sonnet. Both produced matching path tables: no leak, no double free, and a fix for the base's invalid `pr_free_ext_value`. Both seats ran on the same model, so model diversity for Q2 was reduced.

**Checks run** (`/home/vimkim/gh/cb/CBRD-28277-pr-8843`, HEAD = `cfa352de6d`, preset `debug_gcc`, `CMAKE_BUILD_TYPE=Debug`):

| Check | Command | Result |
|---|---|---|
| Build | `just configure-build` (CMake preset `debug_gcc`, Ninja) | pass (exit 0, 1783/1783) |
| Install + workenv | `just install`; `cub-workenv init --preset debug_gcc` | pass (private per-worktree prefix) |
| OOS unit suite | `ctest --no-tests=error -R oos` in `build_preset_debug_gcc` | **73/73 passed** (303 s), including `test_oos_eager_diagnostics` |
| Static check | `cubrid-static-check 7bfcaf7c8c cfa352de6d` | 0 new cppcheck, clang-tidy (bugprone), CPD or lizard flags. Exit 3: cppcheck timed out on `heap_file.c` (base and head) and on head `locator_sr.c`, so cppcheck coverage of those two files is incomplete. |
| Base-vs-head run of the new test | not run | R1 traced the base code and expects the test to fail there at the `ER_SP_UNKNOWN_SLOTID` and `er_errid()` checks. The PR body reports that observation too. The coordinator did not replay it. |

The first ctest attempt failed because of the environment, not the code. The tests had been configured before the workenv existed, so `CUBRID_DATABASES` was empty and `oos_setup_db` failed. Reconfiguring with the workenv loaded fixed it. That failure is not a PR defect.

**Limits.**
- No HA runtime or fault-injection test was run for the `replication.c` and `locator_sr.c` error paths, which the PR itself states are verified only by reading the code.
- No release-build run of the new `ER_REPL_ERROR` branch.
- No corruption injection for S-1.
- The SQL, medium and shell suites were not run here. The PR's `/run all` CI covers them.

## Unverified risks and dropped candidates

- No material unverified risk remains.
- R2 raised U1: earlier OOS items of a row can stay counted without their row after a mid-run error. This is not new to the change, because any error after OOS items are queued has the same effect. The new branch is reachable only through an invariant violation. Classified as a design note, not a risk this change introduces.
- R2 raised U3: `ER_ERROR_SEVERITY` vs the sibling paths' `ER_WARNING_SEVERITY`. Callers act on the returned code, not the severity. Dropped as cosmetic.
- R3 asked whether a skill references a stale name, `vacuum_heap_oos_delete_within_sysop`. The coordinator's brief caused that question, not the PR. Recorded as a skill-maintenance note.
- **Dropped counts:** R1: 6 hypotheses disproven, 1 kept as S-1. R2: 7 disproven, 0 kept. R3: 8 disproven, 2 merged into S-1 and S-2.

### Pre-existing defects (not attributable to this PR; consider separate tickets)

1. **P-1** (`src/transaction/locator_sr.c:11277-11301`, from #7990): the OOS replication items reuse `new_key` after the index loop. That loop sets `new_key` to NULL only when it points at `&new_dbvalue`. For a single-column index (non-function, non-prefix) processed after the PK, `new_key` stays pointed at that index's key in `new_attrinfo`. The `RVREPL_OOS_*` items may therefore carry a non-PK key. The impact on the HA applier was not traced. Source-only, level 2, and worth a focused HA check.
2. **P-2** (`src/transaction/replication.c:386-393`): the `heap_get_class_tde_algorithm` failure branch returns without freeing `class_name`, which leaks it.
3. **P-3** (`src/storage/heap_file.c`, `heap_attrvalue_get_key`, prefix-index branch): when `tp_domain_construct` fails (OOM), the function returns NULL and leaves the cloned value in the caller's `db_value`, which leaks it.

## Budget accounting

- **Mode:** bounded. The user set no absolute budget, and no hard cap was enforced; per-reviewer targets were prompt targets only.
- **Agents:** 3 reviewers (R1 opus, R2 sonnet, R3 sonnet). No retries, continuation agents or nested agents.
- **Measured per-agent usage** (harness-reported subagent tokens and tool calls):

  | Reviewer | Tokens | Tool calls | Target |
  |---|---|---|---|
  | R1 | ~128k | 45 | ~40 |
  | R2 | ~148k | 38 | ~40 |
  | R3 | ~182k | 46 | ~35 |

  R1 and R3 went past their tool-call targets, by about 5 and 11 calls respectively.
- **Coordinator usage:** not measured.
- **Account allowance telemetry:** unavailable.
- **Coordinator reservation:** used for the build, install, the 73-test ctest run, the static check, and a source re-read of the key claims (F5, F7, S-1).
