# Code review: CUBRID/cubrid#9033 (CBRD-28312) at `1cc8b9c104` (attempt 2, delta)

**Goal.** This is attempt 2 of the `cubrid-pr-flow` self-review gate for [CUBRID/cubrid#9033](https://github.com/CUBRID/cubrid/pull/9033), "Reuse per-thread scratch and inline storage on server DML". It checks that the fix commit `1cc8b9c104` resolves the attempt-1 findings at [`2a3afdeaf9`](../code-review-pr9033-2a3afde/report.md) (F1 P2, F2 P3), and that it introduces no regression.

**Most consequential result.** Both attempt-1 findings are fixed, and no new defect was found.
- **F1:** the four scratch tests now run in ctest under the new group `test_oos_sql_deferred_write_scratch`.
  - `ScratchReuseAndCleanupAcrossOutcomes` now uses data that is never compressed (`BIT VARYING STORAGE FORCE_OUTLINE`).
  - It asserts that the row reaches OOS.
  - It disarms its fault hook in a scope guard.
  - The four tests pass alone, together, and with the whole 48-test binary in one process, in each of 3 rounds.
- **F2:** `heap_attrinfo_prepare_oos_insert_requests` reserves both vectors before it serializes any payload, and frees the payload if `push_back` throws. An ASan pattern probe that sweeps failure points shows no leak. Its negative control with the attempt-1 shape leaks.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 (F1 and F2 fixed) |
| Blocking count | 0 |
| Minor findings | 3 non-blocking items (M1–M3), carried over unchanged from attempt 1 |
| Follow-up review required | **No.** No defect remains confirmed, and no material unverified product risk remains. The coverage limits below are optional evidence, not checks required before merge. |
| Coverage | Complete for the delta. The rest of the PR is byte-identical to attempt 1, so attempt 1's coverage still applies. See [coverage.md](coverage.md). |

## Pinned snapshot

- Repository `CUBRID/cubrid`, PR #9033 (Draft, author `vimkim`). Head repo `vimkim/cubrid` `CBRD-28312` → `develop`.
- base `bc65b7167703e3fbff7a45a5fdd99b87043a6fe1`
- head `1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`
- merge base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
- Delta: `git diff 2a3afdeaf918412d3dfae67b2cdb214da55b6b0f 1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`. 3 files, +65/−20, sha256 `791022781da3d1802723273f7a9551493b64305caeadd25e57537441712b9acf`.
- Full comparison: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9`. 19 files, +1039/−114, sha256 `f97911bde2a7b584b592cf4b3027b4760605573c76687f604189d5462a06e192`.
- Base drift: `origin/develop` is at `ce346033393437f62ad6550c5ad7a3dff64c8203`, 18 commits past the merge base.
  - New overlap: [CBRD-28628](http://jira.cubrid.org/browse/CBRD-28628) (`8196f6307f`) changes the LOB directory names in `heap_file.c` and `locator_sr.c`. In `heap_attrinfo_dbvalue_to_recdes` it adds one early `S_ERROR` return of the same shape as the existing `heap_get_class_hfid` failure path, and it does not touch the scratch lease.
  - `git merge-tree` of `origin/develop` and the head is clean. The merged tree was not built.
- The PR base and head were rechecked before publication and were unchanged.

## Resolution of the attempt-1 findings

### F1 [P2] Scratch tests not registered, and `ScratchReuseAndCleanupAcrossOutcomes` failing: **fixed**

**Registration.** [`CMakeLists.txt` L95–L102](https://github.com/CUBRID/cubrid/blob/1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9/unit_tests/oos/sql/CMakeLists.txt#L95-L102) adds the group `test_oos_sql_deferred_write_scratch`. Its filter is `Scratch*:Nested*:ForeignKeyCascade*:Spillover*`. The group joins the shared `set_tests_properties` fixture list at L116.
- Check: the filter-coverage script lists the tests in the binary and the tests each filter selects. Results:

  | Filter group | Tests |
  |---|---|
  | preparation | 12 |
  | routing | 13 |
  | duplicates | 11 |
  | updates | 8 |
  | scratch | 4 |
  | **Sum** | **48** |

  - Unique matches: 48. Binary total: 48. Unmatched: 0. So each test runs exactly once.
  - Output: `evidence/ctest-filter-coverage.txt`.
  - At attempt 1 the filter groups covered 44 of 48 tests.

**Test defect.** [`test_oos_sql_deferred_write.cpp` L2208–L2306](https://github.com/CUBRID/cubrid/blob/1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9/unit_tests/oos/sql/test_oos_sql_deferred_write.cpp#L2208-L2306):
- The OOS rows now set a `BIT VARYING STORAGE FORCE_OUTLINE` column (6000 bytes) instead of a compressible `VARCHAR`.
  - String compression does not apply to bit strings.
  - `FORCE_OUTLINE` selects any non-null value larger than `OR_OOS_INLINE_SIZE` for OOS ([`heap_file.c:14950`](https://github.com/CUBRID/cubrid/blob/1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9/src/storage/heap_file.c#L14950-L14960)).
- Assertions:
  - The inline row asserts `!heap_recdes_contains_oos` (L2239).
  - Both OOS rows `ASSERT_TRUE (heap_recdes_contains_oos (&rec))` (L2267, L2296).
  - So the test now fails loudly if the data ever stays inline again.
- The fault-hook block declares the RAII guard `vfid_fault_guard` (L2275) before any `ASSERT_*`.
  - It calls the existing `heap_oos_test_disarm_fail_before_vfid_lookup()` (`heap_oos.cpp:969`, which stores `false`).
  - So an early `ASSERT` return no longer leaves the one-shot hook armed for the next test.
- `ForeignKeyCascadeWithOosCleansScratch` ([L2378–L2413](https://github.com/CUBRID/cubrid/blob/1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9/unit_tests/oos/sql/test_oos_sql_deferred_write.cpp#L2378-L2413)) switches to `FORCE_OUTLINE` `BIT VARYING` as well.
  - It inserts 3000-byte values with `CAST(REPEAT('AA', 3000) AS BIT VARYING)`, so its cascade now runs over rows that really are stored in OOS.
  - Before, it used repeated-character `VARCHAR` data, which compression could keep inline.

**Coordinator verification** (pinned head, debug_gcc, `evidence/direct-runs-summary.txt`):

| Run | Round 1 | Round 2 | Round 3 |
|---|---|---|---|
| Each of the 4 new tests alone | pass | pass | pass |
| The 4 combined (`--gtest_filter=…scratch filter…`) | 4/4 | 4/4 | 4/4 |
| Whole binary, one process | 48/48 | 48/48 | 48/48 |
| `ctest --no-tests=error -R 'test_oos_sql_deferred_write\|test_oos_reference_errors'` | 8/8, exit 0 (`evidence/ctest-deferred-write.log`) | | |

### F2 [P3] Payload leak on out-of-memory during spill: **fixed**

[`heap_file.c` L15320–L15376](https://github.com/CUBRID/cubrid/blob/1cc8b9c104e47c9c5537e2429130c3b66d2d0ee9/src/storage/heap_file.c#L15320-L15376):
- **Counting loop.** It counts `plan.selected && !plan.reused` over the same `attr_info->num_values` range as the insert loop. That is exactly the complement of the insert loop's `continue` condition.
- **Reserve.** It then reserves `size () + selected_count` in both `payloads` and `requests` before any payload is serialized.
  - `oos_small_vector::reserve` either stays inline when the capacity is ≤ 8, or moves the elements to a `std::vector` that has at least that capacity (`oos_small_vector.hpp:145–165`).
  - So no later `push_back` in the loop allocates.
  - If `reserve` throws, no payload exists yet. The caller's `catch (const std::bad_alloc &)` (L15436) reaches `cleanup`, which frees what `payloads` holds (L15453).
- **Defensive catch.** `push_back (payload)` is also wrapped in `catch (...)`, which frees `payload.data` and rethrows. After the reserve this cannot fire, so it is defense in depth.
  - `payload.data` here is always heap memory: `heap_attrinfo_dbvalue_to_recdes` mallocs when `area_size` is 0.
  - So freeing it is correct.
- **Unchanged ownership.** `requests` holds only copies of the payload pointers, which `payloads` owns. That ownership is unchanged.

**Probe** (`evidence/probe-f2/`):
- **What it is:** a pattern probe compiled with ASan against the pinned `src/storage/oos_small_vector.hpp`. It mirrors the new function line for line, together with the caller's cleanup. It sweeps the number of selected columns from 1 to 40, and makes no allocation fail or the 0th–7th `operator new` call throw.
- **Command:** `g++ -std=c++17 -g -O1 -fsanitize=address -I src/storage -I src/base probe_f2_fixed.cpp && ./probe_f2_fixed`
- **Expected:** no leak; after a throw, `payloads` is empty; when nothing fails, exactly 0 allocations (n ≤ 8) or 2 (n > 8), which come only from `reserve`.
- **Actual:** `runs=360 throws=64 violations=0`, exit 0, no LeakSanitizer report, in 3 of 3 runs.
- **Negative control** (`probe_f2_control.cpp`, the same probe with the reserve and the catch removed, which is the attempt-1 shape): exit 1, `SUMMARY: AddressSanitizer: 4096 byte(s) leaked in 64 allocation(s)`, one leaked payload per throw. So the probe can detect the leak that the fix removes.
- **Limit:** this probe exercises the real container, not `heap_file.c` itself. The production function is covered by the ctest regression runs below.

## Safety facts and effects outside the diff

- The delta's only product change is in `heap_attrinfo_prepare_oos_insert_requests`. It runs from `heap_attrinfo_insert_to_oos`, reached through the prepare-record path (L16223) and the unit-test bridge (L35789).
  - Behavior on success is unchanged: the same payloads and requests, in the same order.
  - On the first allocation it now uses `reserve` instead of growing on `push_back`, so for nine or more OOS columns the vectors are allocated once at the final size rather than at 16 and then doubled.
  - No WAL, HA or lock behavior changes.
- Regression check: `ctest --no-tests=error -R 'test_oos_server$|test_oos_update_reuse_|test_oos_server_crash_recovery'` gives 10/10, exit 0 (`evidence/ctest-oos-server-recovery.log`). This is the same suite set as attempt 1, which also passed 10/10.
- The rest of the PR is unchanged since attempt 1, so its safety facts still hold. These include the lease exclusivity, payload realloc timing, nested-DML fallback, identical WAL postpone bytes and identical HA `oos_oids` order.

## Coverage and verification

See [coverage.md](coverage.md). Checks run at `1cc8b9c104` (debug_gcc preset, install prefix `~/.cub/install/CBRD-28312-pr-9033/debug_gcc`):

| Check | Command | Result |
|---|---|---|
| Build | `ninja -C build_preset_debug_gcc -k 0 cubrid test_oos_sql_deferred_write`, then the `test_oos_reference_errors`, `test_oos_server`, `test_oos_server_crash_recovery` and `test_oos_update_reuse_server` targets; `cmake --install` | exit 0 |
| Filter coverage | `--gtest_list_tests` per ctest filter against the binary | 48 = 48, 0 unmatched |
| Deferred-write and reference-errors ctest | see F1 | 8/8 |
| Direct runs | see F1 | all pass, 3 rounds |
| OOS server, update-reuse and crash-recovery ctest | see above | 10/10 |
| F2 probe and negative control | see F2 | clean 3/3; control leaks |
| `cubrid-static-check 2a3afdeaf9 1cc8b9c104` | | 0 new cppcheck, clang-tidy or CPD findings (`evidence/static-check.md`). Lizard: `heap_attrinfo_prepare_oos_insert_requests` CCN 5 → 10, length 33 → 57, informational. |
| Code style | `indent -l120 -lc120` (2.2.11) on `heap_file.c`; astyle with the CI flags on the test file | 0 diff lines each. The new C++ code in `heap_file.c` sits inside `/* *INDENT-OFF* */` (L15272–L15387). |

The full `just build` still fails on `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp`. This was already the case at the merge base and is not caused by this PR (see attempt 1). Those targets were not built.

**Environment note.** An automatic cmake re-run from a shell without the workenv blanked `CUBRID` and `CUBRID_DATABASES` in the ctest commands. The coordinator re-ran `cmake` after `source .cub-workenv/env.sh` before running any ctest. This affected only the local environment.

**Coverage limits** (carried over from attempt 1 and optional for merge):
- No engine-level ASan run over nested-DML SQL scenarios.
- No HA end-to-end run.
- No build of the merged tree with `origin/develop`.
- No release-preset build.

## Linked testcase PRs

| TC PR | Changed files | `cubrid-tc-rules-check` |
|---|---|---|
| [CUBRID/cubrid-testcases#4833](https://github.com/CUBRID/cubrid-testcases/pull/4833) (`tc/pr-9033` `380241a795` vs `origin/develop`, merge base `97a5ef6c2f`) | 0 | `PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked`, exit 0 |
| [CUBRID/cubrid-testcases-private-ex#5563](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5563) (`tc/pr-9033` `476caed934`, merge base `ec88118bf4`) | 0 | `PASS: 0 error(s), 1 warning(s)`, exit 0. The warning is `rulebook-missing`: the checker looks for `sql/rules/writing-rules.md`, but this repository's rulebook is under `shell/`. It concerns the checker, not this PR. |

Checker output is in `tc/tc-rules-check-*.txt`. Command: `cubrid-tc-rules-check --repo <checkout>/develop --pr 9033 --base origin/develop --fetch`.

The rulebooks were read from `origin/develop`: `sql/AGENTS.md` with `sql/rules/*.md`, and `shell/AGENTS.md` with `shell/rules/*.md`.
- **Nothing to judge:** neither TC PR changes a file, so there is no label, Coverage line, placement, file split or answer file to judge.
- **No TC change needed:** the engine change has no SQL-visible behavior. Its coverage belongs in `unit_tests/oos`, which this delta fixed.
- **Keep both TC PRs open:** the `sql/` rulebook says to close an unchanged Draft TC PR. The user's CUBRID policy overrides that and keeps both TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Unverified risks and dropped candidates

There are no unverified material risks.

**Non-blocking minor items** (carried over unchanged from attempt 1; the code is identical at this head):
- **M1 (hardening):** `heap_pending_record::owns()` compares only the per-thread `record_buf` pointer, so a `RECDES` from a released lease passes `owns()` against the next lease. No current caller is affected. A per-lease generation number would fix it.
- **M2 (detectability):** views that outlive their owner (REPLACE/ODKU `index_attr_info`) now point into live scratch memory, not freed memory. As a result, ASan can no longer flag a future stale read. Nothing reads these views today.
- **M3 (performance, based on code, not measured):**
  - The scratch path adds two `pr_data_writeval_disk_size` calls per OOS column, and each call re-traverses a JSON document.
  - Each thread retains 16 KiB plus up to 64 KiB.
  - `sizeof(heap_pending_record)` grew from 112 to 240 bytes, which counts toward loaddb's retained-memory limit.

**Considered and not raised:**
- The `catch (...)` around `push_back` cannot fire after the reserve. It is harmless defense in depth and not worth a finding.
- The lizard CCN increase comes from the counting loop and the `try` block. It is a style observation, not a defect, so it is not raised, to avoid changing positions on style between rounds.

## Budget accounting

- **Mode:** bounded (no explicit absolute budget). **No hard cap was enforced.**
- **Agents:** none. This was a coordinator-only delta review, as attempt 1's handoff proposed. No independent second seat checked the F2 fix; the source argument, the probe and its negative control agree.
- **Coordinator usage:** unknown, because no telemetry is available. The work was:
  - one incremental debug build and three target rebuilds
  - two ctest runs (18 test entries in total)
  - 15 direct test-binary runs
  - one probe with a control
  - one static check and one format check
  - one TC checker pass
  - publication
- The target of one focused pass was met.

## Artifacts

- Run directory (local): `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-1cc8b9c104-a2/`.
- Published alongside this report:
  - [coverage.md](coverage.md) and [manifest.md](manifest.md)
  - `evidence/`: the filter-coverage output, ctest logs, the direct-run summary, the F2 probe sources with their outputs, the static check, and the TC checker output
- Previous round: [attempt-1 report](../code-review-pr9033-2a3afde/report.md).
