# Code Review Report — CUBRID PR #9657 (CBRD-27267), head `21adf58571`

**Review goal:** verify that PR [#9657](https://github.com/CUBRID/cubrid/pull/9657) now contains only the `pgbuf_peek_stats()` initialization fix chosen after the [previous review](code-review-pr9657-9e3241483f.md), and that the fix and its test are correct.

**Principal result:** `no-confirmed-findings`. The queue policy is back to the base code, both earlier P3 findings are resolved, and the remaining test fails when the fix is removed.

## 1. Snapshot and verdict

| Field | Value |
| --- | --- |
| Comparison | Incremental `9e3241483f..21adf58571`, then merge base to head |
| Base and merge base | `a97aa4000413b996eb94d2fa67ab6ee54ec2c8fc` |
| Previous head | `9e3241483f3750c6d4476e16ced6c95e71e7aaa6` |
| Head | [`21adf5857159b8103f5174eb99b6453ff3c3d0c7`](https://github.com/CUBRID/cubrid/commit/21adf5857159b8103f5174eb99b6453ff3c3d0c7) |
| Patch SHA-256 | `60b02174b0168fc2ce8c1c72dc8231df9bec3b6bd3ba1e81986371e3790f6a1e` (3 files, +74/-0) |
| Review date (KST) | 2026-12-30 |
| Verdict | `no-confirmed-findings`; P0 to P3 all 0; `blocking_count` 0 |
| Follow-up review required | No |

## 2. Resolution of the previous round

| Item | Status |
| --- | --- |
| Decision: keep the policy change or not | Resolved. The author chose to keep only the statistics fix. The conclusion, measurements and remaining uncertainty are recorded in a CBRD-27267 comment. |
| Policy code | Removed. Against the base, `page_buffer.c` adds only two assignments and one test-only bridge. No promote function, big-list macro or old test name remains in `src` or `unit_tests`. |
| F1: no test of the promote call | No longer applies; the call is gone. |
| F2: tests depend on `num_private_chains` | Resolved. The one remaining ctest entry sets `CUBRID_NUM_PRIVATE_CHAINS=0`. The Greptile thread on the same problem has a reply. |
| M1 to M3: PR text and policy test gaps | No longer apply. The PR title and body describe the reduced scope. |

## 3. Safety facts

| Fact | Evidence | Level |
| --- | --- | --- |
| Both outputs are 0 when the private queues are `NULL`. | The new test pre-fills a sentinel and passes at head. | 4 |
| The test detects the regression. With the two store instructions replaced by NOPs in a copy of the debug library, both `EXPECT_EQ` checks fail and show the sentinel. The unmodified control passes. `ldd` confirmed which library each run loaded. | Mutation run | 4 |
| The test cannot pass with the wrong setup, because it first asserts that both queues are `NULL`. | Source | 3 |
| With private queues enabled, behavior is unchanged. The later `size ()` assignments overwrite the zeros. | Source | 3 |
| `statdump` output is unchanged, as the PR body says. On each path to `pgbuf_peek_stats()`, the two slots already hold 0 when the queues are `NULL`. The per-transaction and global arrays start zeroed, `perfmon_copy_values()` copies the whole array, and `perfmon_calc_diff_stats()` copies peek values from the new array. No other code writes these slots. | Source: `perf_monitor.c` | 3 |
| The bridge is not in production builds. It is inside the existing `CUBRID_UNIT_TEST_ENABLED && SERVER_MODE` block. | Source | 3 |

## 4. Coverage and checks

The coordinator reviewed all three changed files directly. No specialist agents were used, because the production change is two assignments. Concurrency, recovery and HA do not apply: the change writes only caller-owned output arguments and touches no lock, page, log record or replicated state.

| Check at head `21adf58571` | Result |
| --- | --- |
| `debug_gcc_unit` configure, build and install | Passed |
| `ctest` for `test_pgbuf_.*_server` with DB fixtures | 6 of 6 passed |
| Mutation of the two assignments | New test fails, as intended |
| `cubrid-static-check a97aa40004 21adf58571` | Exit 0 |

**Static analysis:** cppcheck 0, clang-tidy 0, new clones 0, complexity flags 0. `pgbuf_peek_stats` grew by 2 lines with CCN unchanged at 15; no action is needed.

**TC PRs:** [cubrid-testcases #5595](https://github.com/CUBRID/cubrid-testcases/pull/5595) and [private-ex #6396](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6396) have 0 changed files. A unit test fits this fix, because the regression is not visible through SQL or `statdump`.

```text
cubrid-tc-rules-check origin/tc/pr-9657 (8f1392c7ba) vs origin/develop (merge-base 9022cb29e3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

### Limits

- This review built only the debug configuration. A `release` build was not run.
- SQL, medium and shell suites were not run, and CI for this head was still pending. The earlier `test_shell` failure is covered in the [CI analysis](ci-analysis.md).
- No material unverified risk remains in the changed code.

## 5. Budget

Bounded mode with no enforced hard cap. No specialist agents and no retries. Token use was not measured.
