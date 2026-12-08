# Code review: CUBRID/cubrid#9033 (CBRD-28312) at `2a3afdeaf9`

**Goal.** Self-review gate of `cubrid-pr-flow` (attempt 1) for [CUBRID/cubrid#9033](https://github.com/CUBRID/cubrid/pull/9033), "Reuse per-thread scratch and inline storage on server DML". The PR removes per-row `malloc`/`free` on server `INSERT`/`UPDATE` by leasing a per-thread scratch buffer (`cubthread::entry::m_pending_record_scratch`) to `heap_pending_record` and by replacing OOS plan/ref/payload `std::vector`s with a new `oos_small_vector<T, N>`.

**Most consequential result.** The product code passed every check we ran. No correctness, concurrency, recovery or HA defect was found in it. The PR's **new unit tests** have one blocking defect (**F1, P2**):
- The four new `OosSqlDeferredWrite` tests are never registered with ctest, so CI does not run them.
- One of them, `ScratchReuseAndCleanupAcrossOutcomes`, fails deterministically when run. Its 6000-character `VARCHAR` of repeated `'x'` is compressed, so the row stays inline and the OOS/payload-scratch half of the test never executes.
- That test also leaves a one-shot fault hook armed, which then breaks `NestedPendingRecordsStayIndependent` in the same process.
- With incompressible data, all four tests pass, so the product paths they target behave correctly.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `changes-required` |
| Confirmed findings | P0 0, P1 0, **P2 1** (F1), P3 1 (F2) |
| Blocking count | 1 |
| Follow-up review required | **Yes, narrow delta review only**. After F1 is fixed, recheck the test change and its ctest registration. No material unresolved product risk remains (`follow_up_required: false` in `verdict.json`). |
| Coverage | Complete for all assigned paths. Limits are listed below. |

## Pinned snapshot

- Repository `CUBRID/cubrid`, PR #9033 (Draft, author `vimkim`). Head repo `vimkim/cubrid` `CBRD-28312` → `develop`.
- base `bc65b7167703e3fbff7a45a5fdd99b87043a6fe1`
- head `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`
- merge base `e228a2a9d0342c4c0c04950932300f467a1d3a5c`
- Comparison: `git diff e228a2a9d0342c4c0c04950932300f467a1d3a5c 2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`. 18 files, +993/−113. Patch sha256 `a86e404dc61e6534a75f36dd5d8ea8a1073e78c998646384f7d841713057b7ef`.
- Base drift: the base has advanced 11 commits past the merge base. Two of the files they touch overlap this PR:
  - `src/base/mem_block.hpp` and `src/storage/heap_file.c`, both from CBRD-28399 (`5d89ad57b5`, `bad_block_alloc`).
  - `git merge-tree` of base and head is clean. The merged tree was not built.
- The PR's base and head were rechecked before publication and were unchanged.

## Confirmed findings

### F1 [P2] The new scratch-lease unit tests never run in ctest, and `ScratchReuseAndCleanupAcrossOutcomes` fails when run

- **Location:**
  - [`unit_tests/oos/sql/CMakeLists.txt:50-94`](https://github.com/vimkim/cubrid/blob/2a3afdeaf918412d3dfae67b2cdb214da55b6b0f/unit_tests/oos/sql/CMakeLists.txt#L50-L94): the filter-based `add_test` entries.
  - [`unit_tests/oos/sql/test_oos_sql_deferred_write.cpp:2208-2295`](https://github.com/vimkim/cubrid/blob/2a3afdeaf918412d3dfae67b2cdb214da55b6b0f/unit_tests/oos/sql/test_oos_sql_deferred_write.cpp#L2208-L2295).
- **Failure, part 1: the tests are not registered.**
  - `test_oos_sql_deferred_write` is registered only through four `--gtest_filter` groups (`_preparation`, `_routing`, `_duplicates`, `_updates`).
  - None of the new names matches any of those patterns: `ScratchReuseAndCleanupAcrossOutcomes`, `NestedPendingRecordsStayIndependent`, `ForeignKeyCascadeWithOosCleansScratch`, `SpilloverMixedOwnershipAndWideColumns`.
  - ctest therefore runs 12 + 13 + 11 + 8 = 44 of the binary's 48 tests. The 4 tests left out are exactly the new ones.
  - The PR body's "`test_oos_sql_deferred_write_*` 포함 7/7 통과" does not include them.
- **Failure, part 2: one test fails deterministically.**
  - `ScratchReuseAndCleanupAcrossOutcomes` fails when run alone, in 3 of 3 runs:
    - `:2257` `EXPECT_NE (payload_buf, nullptr)` fails because `payload_buf` is NULL.
    - `:2287` `EXPECT_NE (heap_oos_finalize_record (...), NO_ERROR)` fails because the call returns `NO_ERROR`.
  - Strings of 255 bytes or more are compressed (`OR_MINIMUM_STRING_LENGTH_FOR_COMPRESSION`, `object_representation.h:1490`). `std::string big (6000, 'x')` compresses far below the OOS inline target, so the row stays inline.
  - As a result, no payload scratch is allocated, the move-with-payload path is not exercised, and the armed `heap_oos_test_fail_before_vfid_lookup_once ()` is never consumed.
  - The leftover armed hook fails the next OOS insert in the same process. In a combined run, `NestedPendingRecordsStayIndependent:2342` gets `-2`; that test passes when run alone.
- **Violated intent:** the PR claims unit-test coverage of scratch reuse, payload reuse across normal, error and rollback outcomes, and nested independence. That coverage is not executed in CI. The one test that targets the payload-scratch move and failure release would fail if registered, and it poisons later tests in the same process.
- **Why P2 and not P3:** the change ships a test that fails deterministically, plus test-state leakage that breaks a sibling test. That is a demonstrated defect in the change's own deliverable, not a style or cleanup item. Product code is unaffected (see below).
- **Coordinator replay (evidence level 4):**
  - `ctest --show-only=json-v1 -R test_oos_sql_deferred_write` shows the four filters. Per-filter `--gtest_list_tests` counts are 12/13/11/8, with 0 new tests in each. The binary total is 48 (`evidence/ctest-registration.txt`).
  - The direct run with `--gtest_filter=<4 new tests>` exits 1, with 2 failures (`evidence/new-tests-direct.log`).
  - Run alone: `ScratchReuse...` exits 1 in 3 of 3 runs. `NestedPending...`, `ForeignKeyCascade...` and `SpilloverMixed...` each exit 0 (`evidence/new-test-alone-*.log`).
  - **Product cross-check:** a disposable copy of the test file had only the two `std::string big (6000, 'x'/'y')` values changed to 6000 pseudo-random letters (`evidence/probe-scratch-incompressible/probe.diff`). It was compiled out of tree with the exact compile command and linked against the pinned build. All four new tests pass, in 3 of 3 runs (`evidence/probe-scratch-incompressible/run-{1,2,3}.log`). The scratch move, failure release and nested independence work at the pinned head once the test actually reaches OOS.
  - The registered suites pass: `ctest -R 'test_oos_sql_deferred_write|test_oos_reference_errors'` gives 7/7 (`evidence/ctest-registered.log`).
- **Change attribution:** all four tests and the filters' omission are new in this PR.
- **Fix direction:**
  - In `ScratchReuseAndCleanupAcrossOutcomes`, use incompressible content. Either use a `BIT VARYING ... STORAGE FORCE_OUTLINE` column, as `NestedPendingRecordsStayIndependent` does, or use random bytes. Assert `heap_recdes_contains_oos (&rec)` so the test fails loudly if the row stays inline.
  - Disarm the fault hook at the end of the block (`heap_oos_test_disarm_fail_before_vfid_lookup ()`), or assert that it was consumed.
  - Add the four tests to a ctest filter group, for example `OosSqlDeferredWrite.Scratch*:...Nested*:...ForeignKeyCascade*:...Spillover*` in `_updates` or a new group. Optionally add a guard that every `TEST_F` in the binary is covered by some filter.

### F2 [P3] On out-of-memory, `heap_attrinfo_prepare_oos_insert_requests` leaks the payload it just serialized

- **Location:** [`src/storage/heap_file.c:15347-15348`](https://github.com/vimkim/cubrid/blob/2a3afdeaf918412d3dfae67b2cdb214da55b6b0f/src/storage/heap_file.c#L15347-L15348), with its caller `heap_attrinfo_insert_to_oos` (`:15403-15430`).
- **Failure:**
  - The PR removed the up-front `payloads.reserve (num_values)` and `requests.reserve (...)`.
  - `payloads->push_back (payload)` can now throw `std::bad_alloc` when it spills past the 8 inline slots.
  - At that point `payload.data` has just been malloc'd and is not yet in `payloads`.
  - `cleanup` frees only the entries already in `payloads`, so one value buffer leaks.
- **Reachable preconditions:**
  - The legacy path with no pending record and `!keep_form` (`locator_allocate_copy_area_by_attr_info`, `locator_sr.c:9954/9958`).
  - 9 or more OOS-selected columns.
  - The allocation for the spill fails.
- **Impact:** at most one buffer leaked per out-of-memory event. Nothing is corrupted.
- **Evidence:** reported independently by the systems and recovery/HA reviewers. The pattern probe uses the real `oos_small_vector.hpp`, not the production function. Coordinator replay: `post` mode exits 1 with `LeakSanitizer: 64 byte(s) leaked in 1 allocation(s)`; `pre` mode exits 0 (`evidence/replay-ss1-*.err`). Production reachability is a source argument (level 3).
- **Fix direction:** `reserve` before serializing, as the base did inside the `try`, or free the in-flight payload when `push_back` throws.

## Safety facts and effects outside the diff

| Effect | Fact that makes it safe | Owner | Evidence | Level |
|---|---|---|---|---|
| A per-thread scratch buffer is shared across all DML on a worker thread | At most one lease is live per entry. A nested `heap_pending_record (thread_p)` sees `in_use` and falls back to its own buffers (`heap_pending_record.cpp:51-68`). Only the destructor releases the lease, and a move transfers it. | concurrency, systems | Probes linking production `heap_pending_record.cpp`, `record_descriptor.cpp` and `mem_block.cpp` (ASan) | 4 |
| `payload_buf` is reallocated while views may exist | `reserve_payload_scratch` returns early once `m_payload_used != 0`, and it is called once per prepare, before any `try_alloc_payload` | systems, concurrency | Probe: `reserve(64K)` after an allocation leaves the buffer in place and its bytes intact | 4 |
| Records larger than the 16 KiB `record_buf` | `resize_buffer` moves the record to its own block, and the `S_DOESNT_FIT` loop rebuilds it (`heap_file.c:~16185`) | systems | Probe C(f) | 4 |
| Nested DML while a lease is held: FK cascade, REPLACE delete, ODKU, partition move, copy-area `received` | The nested call falls back. Outer views are read only while the outer lease is held. Every `RECDES` copy is scoped to its owner (`locator_sr.c:6313, 6701, 7960, 10183, 11396`; `query_executor.c:21799, 22030`) | concurrency | Source call chains | 3; engine-level ASan not run |
| Thread-entry reuse | `clear_resources` frees the buffers only in `~entry`. `retire_context`/`recycle_context` assert `!in_use`. Parallel-query workers never run DML procs | concurrency | Source | 3 |
| Estimated vs actual payload size (LOB copy after estimation, domain vs value type) | `heap_attrinfo_dbvalue_to_recdes` mallocs when `length > area_size`, so a scratch slot can never overrun | systems | `heap_file.c:15252-15262` | 3 |
| RVOOS_RECLAIM_POSTPONE / RVOOS_UPDATE_DROP_POSTPONE payload bytes | `oos_pack_reclaim_intent` bytes are identical with the `oos_small_vector<char,320>` buffer. `log_append_postpone` copies the payload before returning | recovery-HA | Probe A: verbatim base vs head function text, 246 cases at -O0/-O2, 0 mismatches (model) | 4 (model) |
| OOS chunk record bytes from the 16 KiB stack fast path | Same header + data bytes as `oos_prepend_header`. The log uses `length`, never `area_size`. Crumbs are copied synchronously | recovery-HA | Source | 3 |
| HA order of `thread_p->oos_oids` (`heap_oos_publish_reused_in_order`) | Base and head produce identical sequences for every mix of reused, single-chunk and multi-chunk columns | recovery-HA | Probe B: exhaustive n=1..11, 261,625 cases, 0 mismatches, plus an oracle (model) | 4 (model) |
| Dropped-ref sets and error behavior | The `heap_recdes_get_oos_refs_impl` template body is identical to base. Vacuum still uses the `std::vector` overloads | recovery-HA | Source diff | 3 |
| `oos_small_vector` semantics | Differential fuzz against `std::vector` across the inline-to-heap boundary, injected `bad_alloc` (strong guarantee), aliasing, moves. The `static_assert` holds for every element type used | systems, recovery-HA | Probes A2 and D (ASan) | 4 |
| GNU indent / astyle policy | Running GNU indent 2.2.11 on the 4 legacy `.c`/`.h` files and astyle on 12 `.cpp`/`.hpp` files produces 0 diff lines | systems | Tool runs | 4 |
| End-to-end OOS behavior at head | `test_oos_server`, `test_oos_update_reuse_{write,reclaim,rollback}` and `test_oos_server_crash_recovery` pass, 10/10 including fixtures | coordinator | `evidence/ctest-oos-server-recovery.log` | 5 |

**Risks cleared by evidence:** scratch overwrite, realloc or free under a live view (the shared question); double free; allocator mismatch; dereference of a disengaged optional; WAL payload drift; stack-buffer escape; HA order drift; container exception safety; `extensible_block` null guards (every dealloc tolerates NULL).

**Remaining uncertainty (not material):** no engine-level ASan run over nested-DML SQL scenarios; no HA end-to-end run; the merged tree with CBRD-28399 was not built. Each of these is backed by a level 3–4 argument with no counter-indication.

## Coverage and verification

See [coverage.md](coverage.md).

Shared challenge: "Can a scratch buffer be overwritten, realloc'd or freed while a view references it?" Both reviewers answered independently and reached the same result: no reachable path. Systems (sonnet) used level 4 probes on the primitives plus level 3 call-site scoping. Concurrency (opus) used a level 4 probe linked to production code plus level 3 call chains.

**Checks run by the coordinator:**

| Check | Result | Artifact |
|---|---|---|
| `just configure` and `just build` (debug_gcc) at head | Engine and libraries build. The build fails only in `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` arity). That breakage is pre-existing at the merge base and not caused by this PR | `evidence/build-failures.txt` (excerpt of the local build logs) |
| ctest registration analysis | The 4 new tests are not run (F1) | `evidence/ctest-registration.txt` |
| 4 new tests, direct run, together and alone | 2 fail together; `ScratchReuse` fails 3/3 alone | `evidence/new-test*.log` |
| Incompressible-data probe of the same tests | 4/4 pass, 3/3 runs | `evidence/probe-scratch-incompressible/` |
| `ctest -R 'test_oos_sql_deferred_write\|test_oos_reference_errors'` | 7/7 pass | `evidence/ctest-registered.log` |
| `ctest -R 'test_oos_server$\|test_oos_update_reuse\|test_oos_server_crash_recovery'` | 10/10 pass | `evidence/ctest-oos-server-recovery.log` |
| `cubrid-static-check e228a2a9d0 2a3afdeaf9` | No new cppcheck, clang-tidy or CPD findings. Lizard: `heap_attrinfo_transform_to_disk_internal` CCN 30→38, `heap_attrinfo_serialize_oos_value` 5→12, new `heap_recdes_get_oos_refs_impl` CCN 15 | `evidence/static-check.md` |
| SS-1 pattern probe replay | Leak reproduced in `post` mode, none in `pre` mode | `evidence/replay-ss1-*.err` |

**Not run:** release-preset build (reviewers compiled 9 changed TUs individually with `-O2 -DNDEBUG -Werror`, all exit 0); UBSan (runtime not installed); HA replication tests; shell/SQL regressions (PR `gha-ci` was pending at the snapshot).

**Not-applicable domains:** none. All five roles were covered across three seats.

## Linked testcase PRs

| TC PR | Changed files | `cubrid-tc-rules-check` |
|---|---|---|
| [CUBRID/cubrid-testcases#4833](https://github.com/CUBRID/cubrid-testcases/pull/4833) (`tc/pr-9033`, `380241a795` vs `origin/develop`) | 0 | `PASS: 0 error(s), 0 warning(s), 0 TC file(s) checked`, exit 0 |
| [CUBRID/cubrid-testcases-private-ex#5563](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5563) (`476caed934`) | 0 | `PASS: 0 error(s), 1 warning(s)`, exit 0. The warning is `rulebook-missing`: the checker looks for `sql/rules/writing-rules.md`, which that repository's base does not have. It concerns the checker, not this PR |

Neither TC PR changes any files, so there are no labels, Coverage lines, placement or answer files to judge against the `sql/` and `shell/` rulebooks.

The engine change has no SQL-visible behavior change: it is an allocation strategy refactor, and its coverage belongs in `unit_tests/oos` (see F1). No TC change is required. Keep both TC PRs open until the final merge handoff (`/cubrid-pr-merge`).

## Unverified risks and dropped candidates

**Non-blocking minor items (not defects at present):**
- **M1, CC-N1 (hardening):** `heap_pending_record::owns()` (`heap_pending_record.cpp:200`) compares only the data pointer, and every lease on a thread reuses the same `record_buf`. A `RECDES` from an earlier, released lease therefore passes `owns()` against the next lease. The probe confirmed this. `resolve()` still checks index, length and prepared state, and no caller pairs a stale record with a newer pending. Suggested fix: add a per-lease generation number.
- **M2, CC-N2 / SS caveat (detectability):** a view that outlives its owner, such as REPLACE/ODKU `index_attr_info` after return (`query_executor.c:21838`, `22075`), now points into live scratch rather than freed memory, so ASan can no longer flag a future stale read. Nothing reads these views today.
- **M3, SS-2 (performance, code-based, not measured):**
  - The scratch path adds two `pr_data_writeval_disk_size` calls per OOS column. For JSON, each call re-traverses the document. Consider reusing the size computed in `determine_disk_layout`.
  - Retained per-thread memory is 16 KiB + up to 64 KiB per entry that has run DML, kept until the entry is destroyed.
  - `sizeof(heap_pending_record)` grew from 112 to 240 bytes (measured). That counts toward loaddb's 8 MiB retained limit (`load_server_loader.cpp:954`).

**Dropped or merged candidates:**
- Systems: SS-1 → F2; SS-3 → F1, with severity confirmed at P2 by the coordinator; SS-2 → M3.
- Concurrency: CC-N1 → M1; CC-N2 → M2.
- Recovery-HA: RH-1 is a duplicate of F2.
- Coordinator: the hypotheses that a stale-buffer view could be read, or that resizing beyond 16 KiB could lose record content, were disproven by probes.
- Pre-existing, not attributed to this PR: `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048/1096/1431` do not compile at the merge base (`heap_alloc_new_pages` now takes 6 arguments). The PR body already notes this.

## Budget accounting

- Mode: bounded (no absolute budget given). **No hard cap was enforced.** Per-reviewer targets were prompt targets of one focused pass, about 45 minutes each.
- Agents: 3 reviewers, no retries, no continuation agents:
  - systems-storage: sonnet/xhigh, about 19.4 min, about 352k tokens (subagent-reported)
  - concurrency: opus/xhigh, about 14.7 min, about 240k tokens
  - recovery-HA: sonnet/xhigh, about 10.8 min, about 245k tokens
- Coordinator usage is unknown; no telemetry is available. Coordinator work: one debug build plus one rebuild, 3 ctest runs, a probe compile, adjudication and publication.
- All targets met. Overshoot is not measurable.

## Artifacts

- Run directory (local): `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-2a3afdeaf9-a1/` (manifest, patch, reviewer reports, evidence).
- Published: this report, [coverage.md](coverage.md), [handoff.md](handoff.md), [manifest.md](manifest.md), the reviewer reports under `reviewer-*/report.md`, and selected `evidence/`.
