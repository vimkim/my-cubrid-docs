# Handoff: delta review after the F1 fix (CUBRID/cubrid#9033)

1. **Goal and stop reason.** This is the self-review gate for `cubrid-pr-flow`. Attempt 1 ended with `changes-required` because of F1 (P2), a defect in the PR's new unit tests. The product code had no confirmed defect. The next review only needs to verify the test fix and any code a cleanup touches.
2. **Identity.**
   - PR: `CUBRID/cubrid#9033` (comparison mode: PR).
   - base `bc65b7167703e3fbff7a45a5fdd99b87043a6fe1`
   - head `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`
   - merge base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
   - patch sha256 `a86e404dc61e6534a75f36dd5d8ea8a1073e78c998646384f7d841713057b7ef`
3. **Locations.**
   - Published review: `my-cubrid-docs/cbrd-28312/code-review-pr9033-2a3afde/` (`report.md`, `coverage.md`, `manifest.md`, `reviewer-*/report.md`, `evidence/`).
   - Local run directory: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-2a3afdeaf9-a1/`.
4. **Open IDs.**
   - **F1 (P2, confirmed, level 4).** Two parts:
     - The four new `OosSqlDeferredWrite` tests are not in any ctest filter.
     - `ScratchReuseAndCleanupAcrossOutcomes` fails because its `VARCHAR` of repeated `'x'` compresses and stays inline, and it leaves `heap_oos_test_fail_before_vfid_lookup_once` armed.
   - **F2 (P3, confirmed pattern / level 3 reachability).** Leak in `heap_attrinfo_prepare_oos_insert_requests` on out-of-memory during spill.
   - **M1–M3:** non-blocking, see the report.
   - No reviewer disagreement remains open.
5. **Scope of the next review.**
   - The new head's diff against `2a3afdeaf9`.
   - `unit_tests/oos/sql/CMakeLists.txt` filter groups.
   - Revisit `heap_file.c` only if F2 or M3 is touched, and recheck the `payloads`/`requests` ownership invariant there.
6. **Commands and environment.**
   - Worktree `/home/vimkim/gh/cb/CBRD-28312-pr-9033`. The workenv is initialized with `--no-db`; build dir `build_preset_debug_gcc`; install dir `~/.cub/install/CBRD-28312-pr-9033/debug_gcc`.
   - The full `just build` fails on the pre-existing vacuum unit tests. Build targets directly with `ninja -C build_preset_debug_gcc test_oos_sql_deferred_write`, then run `cmake --install` if needed.
   - Verify with these commands:
     - `ctest --show-only=json-v1 -R test_oos_sql_deferred_write`. Each new test must appear in some filter, and the per-filter `--gtest_list_tests` total must equal the binary total.
     - `ctest --no-tests=error -R 'test_oos_sql_deferred_write|test_oos_reference_errors'`. All must pass.
     - A direct run of the four tests, together and alone. All must pass.
7. **Budget.** Attempt 1's bounded envelope is spent. The delta review needs a new allocation; one combined reviewer or a coordinator-only check is sufficient.
8. **Proposed assignment.** A single coordinator check of F1. Done when the new tests are registered, all pass in a combined process run, and the scratch test asserts that it reaches OOS (for example `heap_recdes_contains_oos`) and disarms its fault hook.
9. **Finish conditions.**
   - F1 resolved at a pinned new head.
   - No new failures in the registered OOS ctest groups.
   - Any `heap_file.c` change re-examined against F2 and the safety facts in the report.

Resumable request: "Using `cubrid-code-review`, run a delta review of CUBRID PR #9033 from manifest `my-cubrid-docs/cbrd-28312/code-review-pr9033-2a3afde/manifest.md`, previous head `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`; unresolved IDs F1 (P2), F2 (P3)."
