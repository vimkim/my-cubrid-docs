# Code review round 3: CUBRID/cubrid#9124 (CBRD-28276) — back off reruns of interrupted vacuum log blocks

Delta review of [CUBRID/cubrid#9124](https://github.com/CUBRID/cubrid/pull/9124) at a new pinned head. It is the third `cubrid-pr-flow` self-review attempt, run with `cubrid-code-review`. Earlier rounds:
- [Round 1](code-review.md), head `16a127e313`: F1 [P2], fixed in round 2.
- [Round 2](code-review-round2.md), head `d4ef610062`: no blocking defect; P3 items N1-N3.

**Result: no blocking defect.** The two new commits fix N1, N2 and part (b) of N3. The rest of N3, part (a), remains as a P3 item. When a block has no memory for its state, the master rewinds about once a second, as the base already did. Each rewind reruns every later block that also lost its state. Nothing else regressed: F1 stays fixed, and the full `ctest` passes (94/94).

| Field | Value |
| --- | --- |
| Repository | `CUBRID/cubrid`, PR #9124 (`CBRD-28276` → `develop`), author `vimkim`, Draft |
| Comparison | `git diff 6d83da97f72bb59232e0db105e5f5410a8e1150e accadd7daf96ebed1dc759e1ceceeb8d139e77b0` (merge base → head) |
| Delta since round 2 | `git diff d4ef610062dc9af73edfc490673e8613f16cda10 accadd7daf96ebed1dc759e1ceceeb8d139e77b0`. Commits `bd97108b0f` (test allocator) and `accadd7daf` (untracked wait), a fast-forward. Two files, +35/−4. |
| Base | `dd84074ab80659cbc9300d01b36803c032a7a06c` (unchanged) |
| Head | `accadd7daf96ebed1dc759e1ceceeb8d139e77b0` |
| Merge base | `6d83da97f72bb59232e0db105e5f5410a8e1150e` (unchanged) |
| Patch SHA-256 | Full patch `e40dbb9fc69a43bd177903e659b32bb3a72d62c47d6fab5ad0343f9f97132f61`; delta `cead6b7bc95078940a99a29be928677365161e53eb92c5b02645d47ac7778a1d` |
| Snapshot | 2026-12-10 (KST). Head and base were rechecked as unchanged before publication. |
| Linked TC PRs | [cubrid-testcases#4942](https://github.com/CUBRID/cubrid-testcases/pull/4942) and [cubrid-testcases-private-ex#5687](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5687), both still with 0 changed files |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. There is no confirmed P0, P1 or P2 defect, so the blocking count is 0. One P3 item remains (N3a, carried over), along with two low-risk items carried from round 2.
- **Follow-up review required:** no. No material risk is unresolved.

## The delta

1. [`vacuum_retry_schedule.hpp:80-90`](https://github.com/CUBRID/cubrid/blob/accadd7daf96ebed1dc759e1ceceeb8d139e77b0/src/query/vacuum_retry_schedule.hpp#L80-L90): `m_untracked_next_run = now + FIRST_WAIT` moved inside the branch that changes the untracked marker. A later block that has no memory for its state no longer pushes back the wait of the earliest one.
2. [`test_oos_vacuum_retry_schedule.cpp:61-86`](https://github.com/CUBRID/cubrid/blob/accadd7daf96ebed1dc759e1ceceeb8d139e77b0/unit_tests/oos/test_oos_vacuum_retry_schedule.cpp#L61-L86): two changes to the test's replaced allocator.
   - Both replaced `operator delete` overloads are `__attribute__ ((noinline))`.
   - The nothrow `operator new` and `operator delete` are replaced too.
3. A new test, `LaterBlockWithoutMemoryKeepsTheWaitOfTheEarliest`.

## Round-2 findings

| ID | Round-2 finding | Status | Evidence |
| --- | --- | --- | --- |
| N1 [P3] | The schedule test failed a release `-Werror` build (`-Werror=mismatched-new-delete`) | **Fixed.** Compiles with exit 0 on GCC 11.5 and 14.2 (`-O1`/`-O2`/`-O3`/`-Os`) and on clang 19 and 23. Stripping `noinline` brings the error back on GCC 11 and 14, so the attribute is the fix. | Coordinator replayed the compile on GCC 11.5 (exit 0) |
| N2 [P3] | The test binary aborted under ASan (`alloc-dealloc-mismatch`) | **Fixed.** 10/10 under g++ ASan at `-O0`/`-O1`/`-O2` and under clang 23 ASan, with 0 ASan errors. The round-2 test still aborts in the same harness. | Coordinator replayed both: head `[  PASSED  ] 10 tests.`; round-2 test `ERROR: AddressSanitizer: alloc-dealloc-mismatch`, exit 1 |
| N3 (b) [P3] | A storm of allocation failures kept pushing back the earliest untracked block | **Fixed** | See below |
| N3 (a) [P3] | Later state-less blocks can rerun before the 1 s that the log line promises | **Remains.** Now more frequent: see N3a below. | See below |
| Risk R1 | The backoff test's 50 ms lower tolerance is narrow | Unchanged. All runs passed this round. | Tests seat |
| Risk R2 | A shutdown race can drop or duplicate an ERROR line | Unchanged (diagnostics only) | — |
| F1 [P2], round 1 | `bad_alloc` stranded a block | Still fixed: F1 probe exit 0 on GCC 11.5 and 14.2 | Coordinator replay |

### N3 (b) verification

The question was whether moving the assignment can strand a block, or can make the earliest untracked block run before its wait or wait longer than one wait plus one sweep. Two independent checks ran against the real header.

- **Coordinator:** the round-2 R1 master model and F1 probe, rerun on GCC 11.5 and 14.2.

  | Model run | Header | Drained | Earliest untracked block: longest wait from its interruption to its next start |
  | --- | --- | --- | --- |
  | Random failures, 200 trials (GCC 11.5) | head / round 2 | 200 / 200 | 1110 ms / 21910 ms |
  | 60 s storm of allocation failures, 200 trials (GCC 11.5) | head / round 2 | 200 / 200 | **1030 ms / 61030 ms** |
  | 60 s storm, 100 trials (GCC 14.2) | head | 100 | 1020 ms |

- **Tests seat (sonnet):** a separate model (round-2 R2 model plus counters for the earliest block), 64 configurations × 2000 = 128,000 trials, plus a fixed storm scenario.
  - At head, the earliest untracked block never started before its 1 s wait.
  - It never started later than 1000 ms plus one tick. Round 2 did so 177,099 times.
  - A later block never pushed its wait back. Round 2 did so 585,924 times.
  - There were 0 stuck or dropped blocks.
  - In the storm, block 0 reruns every 1100 ms at a 100 ms tick. Round 2 starved it until the storm ended at 25.6 s.
- **Unit test:** the new unit test fails against the round-2 header (`the later block pushed back the wait`; `first_due` −1 vs 90) and passes at head. The coordinator replayed this.
- **Mutation check:** moving the assignment back fails only the new test. Changing `<` to `<=` is equivalent in practice, because every master job start goes through `on_started` ([vacuum.c:9409](https://github.com/CUBRID/cubrid/blob/accadd7daf96ebed1dc759e1ceceeb8d139e77b0/src/query/vacuum.c#L9409)), which clears the marker.

## Confirmed findings (P3, non-blocking)

### N3a [P3, carried over from N3 (a)]: blocks that lost their state can rerun before the 1 s the log line promises, now about once a second during allocation failures

- **Location:** [`is_due`](https://github.com/CUBRID/cubrid/blob/accadd7daf96ebed1dc759e1ceceeb8d139e77b0/src/query/vacuum_retry_schedule.hpp#L133-L141) treats a block with no record as due. The fallback keeps only the earliest state-less block.
- **Mechanism:** the earliest untracked block's wait is no longer pushed back. It becomes due about every second while allocation failures last. Each rewind to it sweeps over later state-less blocks, and those rerun at once. Their ERROR line had said "runs again in 1000 ms at the earliest".
- **Measurements:**
  - In the tests seat's 128,000 trials, such early reruns rose from 16,782 to 988,072. Blocks that have a state still never ran early.
  - Start-to-start gaps stayed at 1 s or more in 99.93% of cases.
  - In the coordinator's storm model they rose from 0 to 1,027,700 per 200 trials.
- **Comparison with the merge base:** the base rewound once per `VACUUM_RETRY_INTERRUPTED_INTERVAL` (1 s) and reran every interrupted block. This is the "as without a schedule" behaviour the header states. It is bounded by the master's own allocation failures, and every block still drains.
- **Impact:** a log line can be inaccurate, and there is rerun work at the base's rate. No data or progress impact.
- **Fix direction (optional):** word the fallback's log line as an estimate. Holding later state-less blocks back would also delay never-interrupted new blocks, so it is not recommended.

## Safety facts for the delta

| Fact | Evidence | Result |
| --- | --- | --- |
| The marker's wait is set whenever the marker changes, including from `NULL_BLOCKID`. A marker cleared by `on_started` and set again later gets a fresh wait. | Level 3 (source) plus level 4 (scripted and randomized models) | Holds |
| A block replaced as the marker by an earlier block becomes state-less and due at once. It does not wait longer than its own 1 s. | Level 4 (models) | Holds (part of N3a) |
| All five replaced allocation forms are defined in the test executable (`nm -C`). The array forms forward to the scalar ones, and the aligned forms pair among themselves. No mismatch remains under ASan with g++ or clang. | Level 4 | Holds |
| `__attribute__ ((noinline))` is accepted by GCC 11/14 and clang 19/23, and is already used in `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp:869` and in `src/`. Windows builds have stopped. | Level 2 + executed compiles | Holds |
| HA, WAL, vacuum data and page formats: untouched. The delta is the in-memory schedule and a test. | Level 2 | N/A |

## Coverage and verification

| Path / invariant | Owner (model) | Evidence | Result |
| --- | --- | --- | --- |
| `vacuum_retry_schedule.hpp` delta | Coordinator (opus), with the tests seat as independent second model | Two models, F1 probe, GCC 11.5 and 14.2 | N3 (b) fixed; N3a remains |
| `test_oos_vacuum_retry_schedule.cpp` delta | Tests seat (sonnet) | Release compiles on 4 compilers; ASan with g++ and clang; bug path; mutations | N1 and N2 fixed |
| Rest of the PR | Unchanged since round 2 | Full `ctest` rerun at head | No regression |
| HA | Not applicable | — | — |
| Linked TC PRs | Coordinator | `cubrid-tc-rules-check`; rulebooks (sql at `ebe52dcbb`, shell at `ddc1e61bb` on `origin/develop`) | 0 files |

Checks run:

| Check | Revision / config | Result |
| --- | --- | --- |
| Incremental build, preset `debug_gcc_unit` (GCC 11.5, Debug) | head | Pass, no warnings in changed files |
| 4 affected tests; `ctest -R 'vacuum\|crash\|retry'`; full `ctest` | head, debug | 8/8; 24/24; **94/94** |
| Release `-Werror` compile of the schedule test (coordinator replayed on GCC 11.5) | head | exit 0 on all compilers; exit 1 with `noinline` stripped |
| ASan run of the schedule test (coordinator replayed) | head vs round-2 test | 10/10, 0 errors vs exit 1 |
| New test against the round-2 header (coordinator replayed) | head test | 1 failed / 9 passed; at head 10/10 |
| F1 probe and R1 master model (coordinator) | head and round-2 headers, GCC 11.5 / 14.2 | Probe exit 0. All trials drained. Longest wait of the earliest untracked block 1030 ms (head) vs 61030 ms (round 2) during the storm. |
| Tests seat's model, 128,000 trials, plus fixed storm | head and round-2 headers | 0 stuck, 0 dropped. Waits as in the table above. |
| `cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 9124 --base origin/develop --fetch` | `tc/pr-9124` `4dcf99022f` | PASS, 0 files, exit 0 |

Limits:
- No running-server out-of-memory reproduction; the evidence is level 4.
- Not run: UBSan (`libubsan` missing), ASan with GCC 14 (`libasan` missing), and Windows.

### Linked TC PRs

Both TC PRs are bot Drafts against `develop` with **0 changed files**: #4942 at `4dcf99022f` and #5687 at `a1dfe0ad03`. I read these rulebooks:
- `sql/AGENTS.md` and `sql/rules/*.md` in cubrid-testcases
- `shell/AGENTS.md` and `shell/rules/*.md` in cubrid-testcases-private-ex

With no TC files, the rulebooks have nothing to apply to. No TC change is required; the engine change is covered by `unit_tests/oos` GoogleTest cases. The TC PRs stay open until the final merge handoff.

```
cubrid-tc-rules-check origin/tc/pr-9124 (4dcf99022f) vs origin/develop (merge-base e2cc911dba)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

## Dropped and pre-existing items

- **Rejected:**
  - A slot refresh for the same marker without `on_started` is unreachable.
  - No master job start bypasses `on_started`. `vacuum.c:6705` is recovery redo only.
  - No allocation form still mismatches.
- **Pre-existing, unchanged from round 2 and not attributed to this PR:**
  - The mid-sweep cursor readjust quirk (source only).
  - The release unit-test build still fails at the merge base on `unit_tests/oos/sql/test_oos_sql_visible_version.cpp:567`, which this PR does not touch.

## Budget accounting

- **Mode:** bounded (the default). No hard cap; prompts set targets only.
- **Agents:** 1 reviewer seat plus the coordinator, no retries. The 2-line header change was analysed by the coordinator, and the tests seat supplied the independent second model.

| Seat | Model | Target | Reported | Subagent tokens (harness) |
| --- | --- | --- | --- | --- |
| Tests + build + second model | sonnet | ~30 min | ~20 min (18.6 min wall clock) | 172 k |
| Coordinator | opus | — | not measured | — |

- **Targets:** met.

## Environment notes

- The tests seat stopped a stray `cub_master` left by the full `ctest`.
- No tracked file changed.

## Artifacts

- Local run directory: `~/.local/state/cubrid-code-review/runs/pr-9124-accadd7daf-a3/`. It holds the manifest, the patches, `reviewer-tests/` and `coordinator/` replays, and the TC checker output.
- The essential evidence is quoted above.
