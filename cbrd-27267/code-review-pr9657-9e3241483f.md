# Code Review Report — CUBRID PR #9657 (CBRD-27267)

**Review goal:** decide whether PR [#9657](https://github.com/CUBRID/cubrid/pull/9657) correctly routes and promotes big private LRU lists into `big_private_lrus_with_victims`, and whether the evidence supports that policy change.

**Principal result:** `needs-decision`. No `P0`, `P1` or `P2` defect was confirmed. The code does what it says: in a live server an idle big list moves to the big queue at head and never does at base. However, neither the author's measurements nor this review's larger A/B runs show a benefit. The ticket leaves the choice between changing and keeping the policy open, and no recorded decision was found.

## 1. Snapshot and verdict

| Field | Value |
| --- | --- |
| Comparison | PR, merge base to head |
| Base and merge base | `a97aa4000413b996eb94d2fa67ab6ee54ec2c8fc` |
| Head | [`9e3241483f3750c6d4476e16ced6c95e71e7aaa6`](https://github.com/CUBRID/cubrid/commit/9e3241483f3750c6d4476e16ced6c95e71e7aaa6) |
| Patch SHA-256 | `f4ae259eb27d6f7e676d09b0a64954742766817568f0a5302ea174fb0d1569da` (3 files, +805/-4) |
| Review date (KST) | 2026-12-30 |
| Verdict | `needs-decision`; P0 0, P1 0, P2 0, P3 2; `blocking_count` 0 |
| Follow-up review required | No for the code as it stands. The decision in section 2 must come before merge. If the code changes, review the delta. |

**Incremental check.** The previous head `3b87916a68040fb9fe6cdc06f461c962753b463b` was under review when the PR moved, so no earlier report or blocking finding exists. The new head is a pure rebase from `6689974ea1` to `a97aa40004`. The PR patch has the same SHA-256 at both heads, and `page_buffer.c`, `lockfree_circular_queue.hpp` and `perf_monitor.c` are the same blobs. Source review done at the previous head therefore applies. The build, tests and static analysis were rerun at the new head.

## 2. Decision required: is the policy change worth keeping without a measured benefit?

- The ticket does not select a direction. It allows "keep the current policy" as an outcome, and asks for the reasons for any change plus agreed acceptance criteria.
- The Stage 1 plan recommended the policy change (its Option 1), asked for approval, and allowed a switch to the statistics fix alone (its Option 2) if the A/B run showed no gain.
- The PR body correctly says that no performance improvement was confirmed.

### What the measurements show

The author's raw data contains shared-LRU counters that the PR body does not report, although reducing the fall-through to the shared LRU is the motivation. In W1 on NVMe the median of `Num_victim_shared_lru_success` was 73 at base and 517 with the change. This review treated that as a possible regression and repeated the workload with more runs. **The increase was not reproduced.**

Median per arm, with a two-sided permutation test on the means:

| Workload | Metric | Base | Head logic | p |
| --- | --- | --- | --- | --- |
| Idle big list, then one `UPDATE` (48 pairs) | elapsed (ms) | 240 | 235 | 0.89 |
| | `Num_victim_shared_lru_success` | 200 | 167 | 0.29 |
| | `t_shared` pages read again afterwards | 138 | 104 | 0.20 |
| Author's W2 shape, 4 clients (24 pairs) | elapsed (ms) | 526 | 448 | 0.71 |
| | `Num_victim_shared_lru_success` | 1774 | 1736 | 0.50 |
| | `Num_victim_other_private_lru_fail` | 418 | 438 | 0.88 |
| 24 concurrent `UPDATE` sessions, 40 private chains, 64M buffer (21 pairs) | elapsed (ms) | 803 | 774 | 0.27 |
| | `Num_victim_shared_lru_success` | 916 | 920 | 0.61 |
| | `Num_victim_other_private_lru_success` | 5063 | 5229 | 0.06 |
| | `Num_victim_other_private_lru_fail` | 4289 | 4220 | 0.98 |

No metric differs significantly in either direction. These runs show neither a benefit nor a regression. They do not prove equivalence, because effects smaller than the run-to-run spread would be missed.

### Options

1. **Keep the policy change.** Accept it as a correctness-of-policy fix without a measured gain, record that reason in the ticket, and add the shared-LRU numbers to the PR body.
2. **Reduce the PR to the `pgbuf_peek_stats()` initialization fix** and keep the current queue policy. This is the fallback in the Stage 1 plan.
3. **Hold the PR** until a longer run on a dedicated host meets an acceptance criterion agreed in advance, such as fewer shared-LRU evictions.

**Reviewer recommendation:** option 2, unless the owner values the policy fix for its own sake. The change touches a concurrent page replacement path, and the plan's own condition for falling back is met.

## 3. Confirmed findings (P3, non-blocking)

### F1 — No test covers the promote call in `pgbuf_adjust_quotas()`

- **Location:** [`page_buffer.c`, the call before "set shared target size"](https://github.com/CUBRID/cubrid/blob/9e3241483f3750c6d4476e16ced6c95e71e7aaa6/src/storage/page_buffer.c#L16051); `PrivateQueueTestGuard` in [the new test](https://github.com/CUBRID/cubrid/blob/9e3241483f3750c6d4476e16ced6c95e71e7aaa6/unit_tests/oos/test_pgbuf_big_private_queue_server.cpp#L76).
- **Problem:** the guard holds `quota.is_adjusting` for the whole test, so `pgbuf_adjust_quotas()` returns at once. The tests reach the helper only through a bridge. The PR body says the `pgbuf_adjust_quotas()` reclassification is verified.
- **Reproduction:** in a copy of the debug `libcubrid.so`, the 5-byte call to `pgbuf_lfcq_promote_big_private_lrus()` inside `pgbuf_adjust_quotas()` was replaced with a NOP. `ldd` confirmed that the test loaded the copy.
- **Expected:** at least one test fails. **Actual:** 3 of 3 pass and the exit status is 0, the same as the unmodified control.
- **Fix:** add a case that releases `is_adjusting`, ages `last_adjust_time`, calls `pgbuf_adjust_quotas()`, and checks the queue sizes.

The production call does work; see the live-server check in section 4. This finding is about regression protection.

### F2 — The new suite fails when `num_private_chains` is small or 0

- **Location:** [`unit_tests/oos/CMakeLists.txt`](https://github.com/CUBRID/cubrid/blob/9e3241483f3750c6d4476e16ced6c95e71e7aaa6/unit_tests/oos/CMakeLists.txt#L554-L560). Greptile reported the 0 case separately.
- **Reproduction:** run `test_pgbuf_big_private_queue_server` with `CUBRID_NUM_PRIVATE_CHAINS=4` and then `=0`.
- **Expected:** the suite does not depend on the caller's setting. **Actual:** all 3 cases fail in both runs. With 4, `bridge_pgbuf_find_idle_private_id()` returns -1. With 0, `SetUp()` fails because the queues are `NULL`.
- **Fix:** set `CUBRID_NUM_PRIVATE_CHAINS` explicitly on the first ctest entry, as the second entry already does.

### Other minor items, from source or data

- **M1, PR body:** add the shared-LRU counters described in section 2.
- **M2, test gap:** no promote call in the tests sees a list that should stay in the ordinary queue, so the "keep" branch and the scan limit with several entries are not exercised.
- **M3, wording:** direct registration in the big queue is rare on the candidate path. `pgbuf_lru_add_victim_candidate()` increments the count and then registers the list, so the first candidate always sees `count_vict_cand == 1` and goes to the ordinary queue. Promotion then depends on quota adjustment. The PR text suggests that registration does most of the work.

## 4. Safety facts

| Fact | Evidence | Level |
| --- | --- | --- |
| Promotion works in production code. After one scan of a 1,675-page table, head moved the list to the big queue by the 8 s sample (quota 910) in 2 of 2 servers. Base kept it in the ordinary queue through 20 s (quota 280) in 2 of 2. | Live server, `statdump` gauges | 5 |
| A list is never stranded or queued twice. Every `produce` follows a won flag CAS or a successful `consume`, and every exit of the promote pass either queues the token again or clears the flag. | Both reviewers independently; stress of extracted queue functions with 8 to 32 workers and 2 to 3 adjusters, 0 violations in 8 runs | 3 for the full path, 4 for the token protocol |
| The non-atomic flag clear is safe. It is the only flag bit, and only the token owner clears it. | Source | 3 |
| `NULL` queues are safe. The promote pass checks both pointers, and private indexes exist only when quota is enabled. | Source; `CUBRID_NUM_PRIVATE_CHAINS=0` test passes | 4 |
| Lock order is unchanged. The promote pass takes no mutex and is limited to `MIN (size, PGBUF_PRIVATE_LRU_COUNT)` entries. | Source | 3 |
| The registration cost is unchanged for lists that are already queued, because the flag check returns first. | Source | 3 |

**Known narrow window.** If a candidate is added between the promote pass's eligibility check and its flag clear, the list stays out of the queues until its next candidate or the next quota adjustment. The existing consumer path has the same race, and its comment accepts it. This is not counted as a finding.

## 5. Coverage

| Area | Reviewer | Result |
| --- | --- | --- |
| Queue routing, promotion, consumption, victim search | Concurrency and storage (Opus), coordinator | Complete |
| `pgbuf_peek_stats()`, bridges, queue setup and teardown | Systems and tests (Sonnet) | Complete; no defect |
| New unit test and `CMakeLists.txt` | Systems and tests, coordinator replay | Complete; F1, F2, M2 |
| Shared question: token invariant | Both, independently | Same answer: no strand, no duplicate, one narrow delay |
| Recovery | Not applicable | No log record, LSA, dirty flag or flush order changes |
| HA | Not applicable | Queue state is in memory only and is not replicated |
| TC PRs [#5595](https://github.com/CUBRID/cubrid-testcases/pull/5595) and [private-ex #6396](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6396) | Coordinator | 0 changed files in both |

### Checks run at head `9e3241483f`

| Check | Result |
| --- | --- |
| `debug_gcc_unit` build and install | Passed |
| `ctest`: `test_pgbuf_*_server` and `test_oos_real_vacuum_*` with DB fixtures | 26 of 26 passed |
| `test_pgbuf_big_private_queue_server`, `--repeat until-fail:15` | 15 of 15 passed |
| Mutation and `num_private_chains` runs | See F1 and F2 |
| `cubrid-static-check a97aa40004 9e3241483f` | Exit 0 |

**Static analysis:** cppcheck 0, clang-tidy 0, new clones 0, complexity flags 0. Unflagged growth: `pgbuf_adjust_quotas` +2 lines, `pgbuf_lfcq_add_lru_with_victims` CCN 6 to 8, and the new `pgbuf_lfcq_promote_big_private_lrus` at CCN 11. None needs action.

**TC rulebook check:**

```text
cubrid-tc-rules-check origin/tc/pr-9657 (8f1392c7ba) vs origin/develop (merge-base 9022cb29e3)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

### Limits

- The A/B runs used the author's two retained `release` libraries, built on the previous base `6689974ea1`. Disassembly shows that `pgbuf_adjust_quotas` differs between them, and the live check shows only one promotes. Their exact source commits are not recorded.
- The A/B host is a shared development server. The runs used several database servers in parallel, short workloads, and 32M or 64M buffers. Large buffer pools and long runs were not measured.
- This review built only the debug configuration at the new head. The `release` build result comes from the PR body.
- SQL, medium and shell suites were not run. CI results are outside this review.
- One stress question stays unmeasured: contention on a single big list's mutex with a large pool. The 24-session run showed no sign of it.

## 6. Candidate disposition

| Candidate | Disposition |
| --- | --- |
| The change increases shared-LRU evictions in W1 | Not reproduced in 48 pairs |
| More failed searches from concentration on big lists | Not observed with 4 or 24 sessions |
| Background threads make exact queue assertions flaky | Not observed in 15 repeats; remains possible in theory |
| The `is_adjusting` check-then-set lets the daemon defeat the test guard | Window is a few instructions; pre-existing pattern |
| Missing test of the promote call, proposed as P2 | Confirmed as P3: a missing test is not a product defect, and the live check passes |
| Omitted shared-LRU metrics, proposed as P2 | Moved to the decision in section 2 and M1 |

## 7. Budget

Bounded mode with no enforced hard cap. Two reviewers were used, with a target of about 25 tool calls each; one used about 20 and the other slightly more than 25. There were no retries. Token use of the whole review was not measured.
