# Code Review Report (Minor Verification) — CUBRID PR #9389 (CBRD-29089)

**Review Goal:** Verify the Option-A minor-cleanup incremental diff [`1457402e77..350792c7a5`](https://github.com/CUBRID/cubrid/compare/1457402e77cca3ad9e41fb12c3a960bcf86434b6...350792c7a5a9e300655aa2f8524a577701f9f8f0) on `CUBRID/cubrid` PR [#9389](https://github.com/CUBRID/cubrid/pull/9389) (`CBRD-29089`) at pinned head [`350792c7a5a9e300655aa2f8524a577701f9f8f0`](https://github.com/CUBRID/cubrid/commit/350792c7a5a9e300655aa2f8524a577701f9f8f0) (building on the prior review at [`1457402e77`](code-review-pr9389-1457402e77.md)), confirming both prior minor items were resolved without introducing any `P0`/`P1`/`P2` regressions.

**Principal Result:** **No confirmed findings (`no-confirmed-findings`)**; `blocking_count = 0`; `minor_findings = []`; **Follow-up review required: `no`**. Both non-blocking items from the `1457402e77` review are cleanly resolved, `cubrid-static-check` (`d9306a74fe..350792c7a5`) passes with 0 new findings, and independent `debug_gcc_unit` builds pass `test_oos_vacuum_server` (19/19) and `test_oos_reference_errors` (14/14).

---

## 1. Snapshot Metadata & Verdict

| Field | Value |
| --- | --- |
| Repository / PR | `CUBRID/cubrid` [#9389](https://github.com/CUBRID/cubrid/pull/9389) (Draft, author `vimkim`, ticket `CBRD-29089`) |
| Comparison Mode | Incremental delta (`1457402e77..350792c7a5`) + cumulative (`d9306a74fe..350792c7a5`) |
| Base / Merge-base SHA | `d9306a74fe69b936509a2da33bcdcf294528a204` |
| Prior Reviewed Head SHA | `1457402e77cca3ad9e41fb12c3a960bcf86434b6` ([prior report](code-review-pr9389-1457402e77.md)) |
| Pinned Head SHA | `350792c7a5a9e300655aa2f8524a577701f9f8f0` |
| Delta Patch SHA-256 | `fd0fd80a7d33cf7567a87e6ef32308a50f2d9b46938c624f68fb34a97e58a0e2` (`+51/-1` across 2 files) |
| Full Patch SHA-256 | `56708b4df03a7e6e1155c64d3019aa0cda5a1be6311f9439dd64a83aa913b708` (`+149/-3` across 4 files) |
| Review Date (KST) | `2026-12-22` |
| Incremental Files (`1457402e77..350792c7a5`) | [`src/transaction/locator_sr.c`](https://github.com/CUBRID/cubrid/blob/350792c7a5a9e300655aa2f8524a577701f9f8f0/src/transaction/locator_sr.c#L11023-L11027) (+4/-1), [`unit_tests/oos/test_oos_reference_errors.cpp`](https://github.com/CUBRID/cubrid/blob/350792c7a5a9e300655aa2f8524a577701f9f8f0/unit_tests/oos/test_oos_reference_errors.cpp#L312-L357) (+47/-0) |
| Linked TC PRs | [`CUBRID/cubrid-testcases#5270`](https://github.com/CUBRID/cubrid-testcases/pull/5270) (`tc/pr-9389`, `changedFiles: 0`), [`CUBRID/cubrid-testcases-private-ex#6025`](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6025) (`tc/pr-9389`, `changedFiles: 0`) |
| Verdict | `no-confirmed-findings` (`P0: 0, P1: 0, P2: 0, P3: 0`; `blocking_count: 0`; `minor_findings: 0`) |
| Follow-up Review Required | `no` |

---

## 2. Confirmed Findings

None. Zero `P0`, `P1`, `P2`, or `P3` defects were found in `1457402e77..350792c7a5` or the cumulative diff.

---

## 3. Resolution of Attempt-1 Minor Items & Delta Safety Facts

| Prior Minor Item / Delta Change | Verification & Safety Facts | Evidence Level | Status |
| --- | --- | --- | --- |
| `src/transaction/locator_sr.c:11023-11027`: wrap `(void) heap_recdes_get_oos_references (thread_p, &resolved_recdes, orphan_refs)` with `er_stack_push ()` / `er_stack_pop ()` | `er_stack_push ()` (`error_manager.c:2407-2413`) pushes a clean `er_message` onto `cuberr::context::m_stack`; on OOM `std::deque::emplace_back` provides the strong exception guarantee and throws `std::bad_alloc` before `er_stmt_fail_save_on_push ()` or `er_stack_pop ()` runs (no silent frame mismatch). Inside the wrapped call, every throwing `push_back` / debug `std::string` allocation is caught by `heap_recdes_get_oos_slots ()`'s `catch (const std::bad_alloc &)`, all stub parsers (`heap_oos_parse_inline_stub`, `or_get_oos_stub`, `or_get_oid`, `or_get_bigint`) are allocation-free, and `er_set` for `ER_OUT_OF_VIRTUAL_MEMORY` (~81–105 bytes) fits within `ER_EMERGENCY_BUF_SIZE` (256 bytes, `error_context.hpp:32`), so no exception can escape and skip `er_stack_pop ()`. For `!SERVER_MODE` (`SA_MODE` `loaddb`), `er_stmt_fail_scope_depth == 0` (and both error codes map to `ER_STMT_FAIL_NONE`), leaving `locator_filter_errid ()` (`11121`) and `assert_release (error_code == ER_FAILED || error_code == er_errid ())` (`11180`) intact with the original `locator_insert_force ()` error. | Level 3 (complete source path proof) | Resolved |
| `unit_tests/oos/test_oos_reference_errors.cpp:312-341`: `ReferencesRejectCorruptedStubContent` | Overwrites stub 1's 8-byte packed word (offset `+3 * OR_INT_SIZE + OR_OOS_INLINE_SIZE + OR_OID_SIZE`) while keeping field boundaries and non-null OID intact; tests `0` (`< min_length`), `DB_MAX_STRING_LENGTH + 1` (`> max_length`), and `((UINT64) OR_OOS_KIND_RESERVED << OR_OOS_KIND_SHIFT) \| 100` (`0x6000000000000064`, unsigned shift keeps sign bit 63 clear to hit `*kind == OR_OOS_KIND_RESERVED` at `object_representation.h:1886`) under both `skip_pending_stubs = false` and `true`, verifying `-1396` and `refs.empty ()`. | Level 4 (`test_oos_reference_errors` 14/14) | Resolved |
| `unit_tests/oos/test_oos_reference_errors.cpp:343-357`: `PendingOnlyRecordHasNoReferences` | Sets `oid_Null_oid` on a 1-stub record: `skip_pending_stubs = true` returns `NO_ERROR`, `er_errid () == NO_ERROR`, and empty `refs`; `skip_pending_stubs = false` fails with `ER_HEAP_OOS_BAD_INLINE_HEADER` and empty `refs`. | Level 4 (`test_oos_reference_errors` 14/14) | Resolved |

---

## 4. Static Analysis Summary (`cubrid-static-check`)

Command run against base `d9306a74fe69b936509a2da33bcdcf294528a204` and head `350792c7a5a9e300655aa2f8524a577701f9f8f0` using the `debug_gcc_unit` server `compile_commands.json` generated for the pinned commit:

```text
cubrid-static-check d9306a74fe69b936509a2da33bcdcf294528a204 350792c7a5a9e300655aa2f8524a577701f9f8f0
Exit status: 0
```

| Check | New Findings | Time |
| --- | --- | --- |
| `cppcheck` (high-signal rules) | 0 | 48 s |
| `clang-tidy` (`bugprone-*`) | 0 | 8 s |
| Duplicated code (PMD CPD, 100+ tokens, against all of `src/`) | 0 | 8 s |
| Function complexity (`lizard`) | 0 | 2 s |
| Total wall time | | 49 s |

**Function complexity (`lizard`):**
- `xlocator_force` (`src/transaction/locator_sr.c:10881`): CCN `59`, length `312 -> 315 (+3)`
- `heap_recdes_get_oos_slots` (`src/storage/heap_file.c:38525`): CCN `23`, length `99 -> 102 (+3)`
(Both below flag thresholds: CCN +5, length +100, or new function with CCN >= 15. `heap_file.h` was analyzed through changed `.c`/`.cpp` files that include it.)

---

## 5. Verification Commands & Coverage Limits

| Check | Revision / Preset | Command | Outcome | Scope / Notes |
| --- | --- | --- | --- | --- |
| Static analysis | `d9306a74fe..350792c7a5` (`debug_gcc_unit` server compile DB) | `cubrid-static-check d9306a74fe69b936509a2da33bcdcf294528a204 350792c7a5a9e300655aa2f8524a577701f9f8f0` | **Passed** (exit `0`) | 0 new cppcheck, clang-tidy, CPD, or complexity findings |
| Local build & install | `350792c7a5` (`debug_gcc_unit`, GCC 11.5.0) | `just build-and-install` (`Debug`, `UNIT_TEST_OOS=ON`) | **Passed** (exit `0`) | Rebuilt `locator_sr.c` (`cubrid`, `cubridsa`) and `test_oos_reference_errors` cleanly |
| Focused OOS unit tests | `350792c7a5` (`debug_gcc_unit`) | `ctest --test-dir "$CUBRID_BUILD_DIR" --no-tests=error -R "^(test_oos_reference_errors\|test_oos_vacuum_server)$" -V` | **Passed** (`4/4` ctests, 3.31 s) | `test_oos_vacuum_server` `19/19`; `test_oos_reference_errors` `14/14` (including `ReferencesRejectCorruptedStubContent` & `PendingOnlyRecordHasNoReferences`) |
| GitHub Actions checks (at snapshot) | `350792c7a5` | `gh pr view 9389 --json statusCheckRollup` | **Passed** on lint & Greptile; `gha-ci` **Pending** | `Check TC PRs`, `license`, `pr-style`, `code-style`, `cppcheck`, `memory-monitor-check`, `Greptile Review` `SUCCESS`; `gha-ci` build & suite jobs `PENDING` |

**Linked TC PRs:** `CUBRID/cubrid-testcases#5270` and `CUBRID/cubrid-testcases-private-ex#6025` both have `changedFiles: 0`.
**Coverage Limits:** Local `release_gcc_unit` was not rebuilt in this minor-verification pass, and `gha-ci` jobs at head `350792c7a5` were still `PENDING` at snapshot review time (`gha-ci` does not run `UNIT_TEST_OOS`).

---

## 6. Budget Accounting

- **Budget mode:** `bounded` (default; no explicit user ceiling).
- **Hard cap enforced:** `none` (scoped delta verification + coordinator replay; overshoot possible and disclosed).
- **Agent count:** 1 focused delta specialist reviewer (`delta-systems-recovery` on `Gemini Neon (High)`) + coordinator (`cubrid-static-check`, `debug_gcc_unit` build, `ctest`, publication).
- **Measured usage / telemetry:** Exact per-agent token and quota telemetry is unavailable (`unknown`).
