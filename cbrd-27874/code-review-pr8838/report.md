# Code review: PR #8838 (CBRD-27874) at `43ad462780`

**Goal:** Review [CUBRID/cubrid#8838](https://github.com/CUBRID/cubrid/pull/8838),
"[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup", at its
pinned head.

**Result:** No confirmed defect. The change does what it claims.
- Both changed paths now read the two variable offset table (VOT) entries
  through the bounds-checked `heap_recdes_get_var_offset_pair()` before they
  decide NULL or OOS.
- For every well-formed record, the NULL/OOS decision is identical to the base
  code.
- The new rejection set equals the set of inputs on which the base code read
  past `recdes->length`.
- The two new unit tests and the OOS ctest suite pass on the head.

Two non-blocking test suggestions remain (see [Minor suggestions](#minor-suggestions-non-blocking)).

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. All planned coverage finished, and no material unverified risk remains. The minor suggestions are optional. |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Repository | `CUBRID/cubrid` |
| Comparison | PR merge base to head: `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 43ad462780e7167754ea6423d7a667c81904727c` |
| Base (`develop` at PR base) | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` (same as base; the head is one commit on top) |
| Head | `43ad462780e7167754ea6423d7a667c81904727c` |
| Patch SHA-256 | `fe9b3fe8d471b6fff0fe2b6083d88ef4d78c0edd3fd563db56f5b645c57f5742` |
| Snapshot | 2026-11-30, rechecked unchanged at 2026-11-30T23:33+09:00 before publication |
| Coverage table | [coverage.md](coverage.md) |
| Evidence | [evidence/](evidence/): probe sources and replays, ctest summaries ([first run](evidence/ctest-oos-first-run-summary.txt), [concurrent rerun](evidence/ctest-oos-concurrent-rerun-summary.txt), [test_oos_server](evidence/ctest-test-oos-server.txt)) |
| Reviewer reports | [systems-storage](reviewers/systems-storage.md), [concurrency-recovery-ha](reviewers/concurrency-recovery-ha.md) |

## Changed paths

| Path | Change |
|---|---|
| `src/storage/heap_file.c` | `heap_midxkey_get_oos_extra_size()`: replaces the unbounded `OR_VAR_IS_NULL()` with `heap_recdes_get_var_offset_pair()`, and returns 0 on a malformed table. Adds the `bridge_heap_midxkey_get_oos_extra_size()` unit-test seam inside `#if defined(CUBRID_UNIT_TEST_ENABLED)`. |
| `src/transaction/locator_sr.c` | `locator_fixup_oos_oids_in_recdes()`: replaces the unbounded `OR_VAR_IS_NULL()` and the byte/short-only `switch (offset_size)` with the shared reader. A malformed table fails with `ER_HA_GENERIC_ERROR` "malformed variable offset table while applying replicated heap record". |
| `unit_tests/oos/test_oos_server.cpp` | Adds `ReplicaFixupRejectsTruncatedVariableOffsetTable` and `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds`. |

There are no renames, deletions, submodule changes or binary files.

## Confirmed findings

None.

## Minor suggestions (non-blocking)

These are test-coverage suggestions. They are not code defects, so the
confirmed-finding counts exclude them.

**M-1. No test covers the 4-byte offset VOT replica fixup, which now succeeds.**
- **Raised by:** SYS-1 (systems-storage) and HA-1 (concurrency-recovery-ha), independently.
- **Base behaviour** (`locator_sr.c`): the removed `switch (offset_size)` reached
  `default: assert_release (false); error = ER_FAILED;` for a 4-byte offset
  record that has a non-NULL variable column.
  - Debug builds abort.
  - Release builds return `ER_FAILED` without `er_set`, and the applier stops on
    that flush error.
- **Head behaviour:** the shared reader handles all three offset sizes, so such
  rows now apply.
- **Reachability** (source level): `heap_attrinfo_get_record_header_size()`
  selects 4-byte offsets when header plus payload after OOS demotion exceeds
  `OR_MAX_SHORT`. Existing fixtures such as `test_oos_identity_stamp.cpp` already
  build 4-byte OOS records.
- **The PR body does state the change:** "4바이트 offset VOT도 공용 reader로
  처리합니다".
- **The gap:** `build_replicated_heap_recdes()` hard-codes 2-byte offsets, so the
  new success path has no test.
- **Suggestion:** add a fixup test that uses an `OR_OFFSET_SIZE_4BYTE` record.

**M-2. The midxkey truncation assertions cannot detect a regression without a sanitizer.**
- **Raised by:** SYS-2 (systems-storage).
- **Why:** on the truncated inputs, both the base and the head return 0.
  - The base read past the record, and then `heap_recdes_get_oos_inline_stub()`
    rejected the record.
  - The only observable difference is memory safety. The repository presets
    include no AddressSanitizer build.
- **Test comment mismatch:** the comment says "the value read reports the
  corruption", but the test never reads the value.
- **What still protects the change:** the replica test, which fails on the base
  through its error-message assertion, and the well-formed 1000/0 checks.
- **Suggestion:** put the truncated record at the end of a page whose next page
  is `PROT_NONE`. Alternatively, state that the test depends on a sanitizer, and
  either drop the value-read claim or exercise the value read.

## Safety facts and effects outside the diff

| ID | Changed behaviour and dependent consumers | Safety fact | Evidence (level) | Result |
|---|---|---|---|---|
| S1 | NULL/OOS decision in both callers; consumers are midxkey buffer sizing and replica OOS-OID accounting | `OR_GET_VAR_OFFSET (entry) == OR_GET_VAR_OFFSET (next_entry) \|\| !OR_IS_OOS (entry)` equals the old `OR_VAR_IS_NULL` followed by `OR_IS_OOS` for 1-, 2- and 4-byte entries, using the same `OR_GET_BYTE/SHORT/INT` accessors and signedness | A probe built from the pinned header macros: `cases=663679104 mismatches=0`. The coordinator replayed it ([evidence/replay-probe.txt](evidence/replay-probe.txt)). Level 4 for the macro algebra, level 3 for the callers. | Cleared |
| S2 | New rejection of short records | `heap_recdes_has_valid_header()` checks `length >= OR_MVCC_MIN_HEADER_SIZE` before `OR_HEADER_SIZE()`. `heap_recdes_read_var_offsets()` rejects exactly when `(location + 2) * offset_size > length - header` (`heap_file.c:11779-11820`). | Source argument (level 3) | Cleared |
| S3 | No false rejection of well-formed records | A well-formed VOT holds `n_variable + 1` entries inside the record, so every `location <= n_variable - 1` passes | Model of the pinned predicate: `checked 572400 false_rejects 0` over offset sizes 1/2/4, headers 8-40 and 1-159 variables. The coordinator replayed it ([evidence/replay-bound-model.txt](evidence/replay-bound-model.txt)). Level 3-4 (model). | Cleared |
| S4 | midxkey buffer size after a 0 return | On every input, the head returns the same value as the base. A malformed table makes `heap_attrvalue_point_variable()` fail through the same bound (`er_set ER_GENERIC_ERROR`) before anything is written to the midxkey buffer. | Source argument (level 3) | Cleared |
| S5 | Representation used for `location` | midxkey uses the record's own representation through `heap_midxkey_locate_record_attr()`. The replica fixup uses `last_classrepr`, and replicated rows are written in, and relabelled to, the last representation (`locator_sr.c:9043`). | Source (level 2-3) | Cleared, not worse than the base |
| S6 | HA error propagation | The new `er_set (ER_HA_GENERIC_ERROR)` matches the sibling errors in the same function. The `assert_release (error_code == ER_FAILED \|\| error_code == er_errid ())` at `xlocator_repl_force` `exit_on_error` holds. `goto end` still runs `heap_attrinfo_end()`. | Source (level 2) | Cleared |
| S7 | Concurrency and recovery | Both functions only read a caller-owned buffer and add no lock, latch or shared state. No recovery, undo, redo or vacuum path reaches them. | Source and grep (level 2) | Not applicable |
| S8 | Behaviour of the new tests | Both new tests pass on the head, together with the rest of `test_oos_server` (43 tests) | `ctest -R "^test_oos_server$" --verbose` exit 0 (level 4) | Passed |

No material safety fact remains unproven.

## Verification

All commands ran in `/home/vimkim/gh/cb/CBRD-27874-pr-8838`, a clean checkout at
`43ad462780e7167754ea6423d7a667c81904727c`. The build used the `debug_gcc`
preset with `UNIT_TEST_OOS=ON`.

| Check | Command | Result |
|---|---|---|
| Build | `just configure-build` (CMake preset `debug_gcc`) | Passed, exit 0 |
| OOS suite, first run | `ctest --no-tests=error -R oos --output-on-failure` | 70 of 73 passed. `test_oos_concurrent_insert_1` timed out at 60 s with no error output, while the host load average was about 36. Tests 2 and 3 then failed only because `oosconcurdb is already running; refusing to stop it`. |
| OOS concurrent group, rerun | `ctest --no-tests=error -R "oos.*concurrent" --output-on-failure` | 6 of 6 passed: test 1 in 50.3 s, test 2 in 42.0 s, test 3 in 39.3 s. Exit 0. |
| New tests | `ctest --no-tests=error -R "^test_oos_server$" --verbose` | `ReplicaFixupRejectsTruncatedVariableOffsetTable` OK and `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds` OK. `[  PASSED  ] 43 tests`. Exit 0. |
| Macro equivalence probe (replayed) | `gcc -O2 -fwrapv -o probe probe.c && ./probe` | `cases=663679104 mismatches=0`, exit 0 |
| Bound model (replayed) | `python3 -I bound_model.py` | `checked 572400 false_rejects 0`. Truncated lengths 10, 8 and 4 are all rejected. Exit 0. |

The first-run timeout is attributed to host load, not to this change, for three
reasons:
- The concurrent-insert table is `CREATE TABLE ... (id INT PRIMARY KEY, payload
  VARCHAR(6000) STORAGE FORCE_OUTLINE)`. Its single-column key does not use the
  midxkey path changed here.
- The test is not an HA replica test.
- All of its inserts that had finished had succeeded, and the rerun passed.

Not run:
- `cubrid-static-check` (optional).
- An AddressSanitizer build.
- An end-to-end HA replication run with 4-byte-offset OOS rows.
- The new truncation tests against the base build.

## Coverage, limits and dropped candidates

Every changed path has an owner and a terminal result ([coverage.md](coverage.md)).
- **Shared challenge:** "Can any well-formed or production-reachable record be
  handled worse after this change?" Both reviewers answered it independently
  (opus and sonnet), and both answered no.
- **Limits:**
  - The HA success path for 4-byte-offset OOS rows is supported only by source
    reasoning (M-1).
  - Memory-safety regressions in midxkey sizing are not observable without a
    sanitizer (M-2).
- **Dropped candidates:**
  - **systems-storage:** two P3 test items were kept as M-1 and M-2. Seven
    hypotheses were rejected with evidence: signedness, pointer-cast addressing,
    bound overflow, header over-read, midxkey undersizing, bridge leakage, and OOS
    count masking.
  - **concurrency-recovery-ha:** HA-1 was merged into M-1. Its claim that the PR
    text omits the change was dropped, because the PR body states it. Six
    hypotheses were rejected.
- **Pre-existing observations** (not attributed to this PR):
  - `heap_recdes_contains_oos()` and `or_replace_rep_id()` read the record
    header before the fixup without a length check (`locator_sr.c:9043`, `:9290`).
  - A fixup error aborts the whole force area instead of using the per-row
    error list.

## Budget accounting

| Item | Value |
|---|---|
| Mode | Bounded (default). The user set no explicit limit, and no hard cap was enforced. |
| Agents | 2 reviewers (opus systems-storage, sonnet concurrency-recovery-ha). The roles were combined because the change is small (3 files, +114/-26). The coordinator did the builds, tests and replays. No retries. |
| Per-reviewer target | About 25 minutes each. Both finished within it (305 s and 573 s). |
| Measured usage | Subagent tokens: 108,122 (opus) and 202,153 (sonnet). Coordinator usage is unknown. |
| Interruptions | The coordinator session reached an account usage limit after the test setup. It resumed after the reset without restarting any reviewer. |
