# Coverage: code review of CUBRID/cubrid#9314 (CBRD-29075)

This table supports [code-review.md](code-review.md). The snapshot is base `a121b471cc39812e3fa97768223e949a0306d9d5`, head `6ea522cb1a8dc5c6b316dc0e762b588b9148c33c`, merge base `a121b471cc39812e3fa97768223e949a0306d9d5`, and patch SHA-256 `72c0f74dea83d7f32c83513dac9bf8e4e091de9e4bc0c73fa1881b51ec6ce945`.

Reviewers:

- **R1** (opus): systems and concurrency.
- **R2** (sonnet): consumers and ordering, as challenger.
- **C**: the coordinator.

Evidence levels:

- **L2:** source locations.
- **L3:** a complete path argument.
- **L4:** an executed probe against the pinned code.

| Path or invariant | Owner | Invariant checked | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/base/system_parameter.c` prm_Def (5395-5433) | R1, R2, C | Range is [1, 4000] in all builds. Values ≤ 0 and > 4000 are refused. | C probe `sysprm_check_range` / `sysprm_get_range` (L4); R2 sibling probe (L4) | Pass | — |
| `src/base/system_parameter.c` `prm_tune_parameters` (11118-11134) | R1, R2, C | After load, concurrency ≥ core count and worker ≥ concurrency. | C probe `sysprm_load_and_init` on 8 cores: (1,1)→(8,8), (79,5)→(79,79), worker=2→(48,48) (L4) | Pass | Duplicate of the run-time rule: M3 (suggestion) |
| Load and boot order (`network_sr.c:1294/1333/1342`, `boot_sr.c:2060`, `server_support.c:653-675`) | R1, R2 | `css_init` reads only tuned values. No force or reload path bypasses the tune. | L3, both independently | Pass | — |
| `src/thread/concurrency_slot.cpp` `tune_request_parameters` (1033-1043) | R1, R2 | Body identical to the base `tune_parameters`. Arguments equal the old locals. | Diff against base (L2) | Pass | — |
| `concurrency_slot.cpp` `check_and_propagate_parameters` (1046-1067) | R1, R2 | A value set at run time is raised before it reaches the pool. | L3, both | Pass | Not run live (TC-1). M1 re-propagation (P3). Pre-existing lost-update race. |
| `src/thread/concurrency_slot.hpp` (+10) | R1, R2, C | Declaration matches the definition. SERVER_MODE guard. Exported symbol. | Build and link of `test_system_parameter` (L4) | Pass | — |
| `thread_worker_pool_elastic.hpp` / `thread_worker_pool_impl.hpp` per-core split | R1, R2 | Every core gets at least one slot and worker when concurrency ≥ core count. | L3 | Pass | Optional assert: M6 |
| `system_core_count ()` stability (`resources.cpp:193-280`) | R1, R2 | One value for the process life. | L3, both | Pass | Container CPU limit not tested |
| `unit_tests/system_parameter/CMakeLists.txt`, `test_request_parameters.cpp` | R2, C | The test builds, links, and passes. Its assertions follow from the function. | C build and ctest: 7 cases / 51 assertions, all 24 / 208 pass (L4) | Pass | Test strength: M4, M5. CI runs no unit tests. |
| Client, SA, HA utilities, paramdump | R2, C | Not affected by the server-build limit change. | L2 | Not applicable | — |
| Storage, recovery, WAL, replication | C | No page, log, or replication code touched. | Diff inventory | Not applicable | — |
| Other TCs that depend on the old limit | R1, R2, C | No TC expects SET below the core count to fail. | `git grep` over the TC repos (L2) | Pass | M2: `shell_perf` cbrd_28402/cbrd_28867 comments |
| `cubrid-testcases#5179` | C | — | 0 changed files; checker PASS | No review needed | Keep open until the final merge handoff |
| `cubrid-testcases-private-ex#5926` `cbrd_29075.sh` | C | Rulebook: placement, file split, premises, bug path, verdicts, environment, cleanup | Checker PASS (format). Manual read of the rulebook (L2). | **TC-1 (P2)** | Add a verdict on the effect of the SET in scenario B. Rerun on debug and release. |

## Shared question SQ1

**Question:** at startup or at run time, can a value below the core count reach a consumer before it is raised?

| Reviewer | Model | Answer | Basis |
|---|---|---|---|
| R1 | opus | No | S1 to S3 (L3). Hosts above 4000 cores are a pre-existing, unreachable edge. |
| R2 | sonnet | No | Same facts reached independently (L3). L4 for the range and startup probe. Same edge case found. |

## Not run

- Live `cub_server` with `SET SYSTEM PARAMETERS` and the daemon tick.
- Release build of this checkout.
- Container cgroup CPU limit.
- CI run evidence. CI is outside this review.
