# Code review: PR #8838 (CBRD-27874) at `b486a53143`

**Goal:** Review [CUBRID/cubrid#8838](https://github.com/CUBRID/cubrid/pull/8838),
"[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup", at
pinned head `b486a531436ff6e6edcd4ff77561d288d10ad1e4`.

**Result:** No confirmed defect, and no open suggestion.
- The new head is a rebase of the two previously reviewed commits onto a newer
  `develop` (`fc874e82ad`). It changes no content: `git range-diff` marks both
  commits `=`, and the patch IDs are equal.
- None of the 57 new `develop` commits changes the reviewed functions, their
  callers, the VOT macros, or `unit_tests/oos/test_oos_server.cpp`.
- At the rebased head, the OOS unit suite passed 73 of 73, including the PR's
  three VOT tests. Seven `develop` OOS vacuum tests were excluded because
  `develop` itself does not build them (see "Pre-existing issue on the new
  base").

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. All planned coverage finished, and no material unverified risk remains in the PR's scope. |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Minor suggestions | none |
| Repository | `CUBRID/cubrid` |
| Comparison | PR merge base to head: `git diff fc874e82ad819596628c9503d260dfd7b7b0756a b486a531436ff6e6edcd4ff77561d288d10ad1e4` |
| Delta since the previous review | `git range-diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5..0db6b0d5f3ed114230db013c2cd5b416ce5f8b56 fc874e82ad819596628c9503d260dfd7b7b0756a..b486a531436ff6e6edcd4ff77561d288d10ad1e4`: both commits `=` |
| Base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `b486a531436ff6e6edcd4ff77561d288d10ad1e4` |
| Patch SHA-256 | `502b31d12eb6f68f841e3e5a9a30afe42aee5365105ac737a04400c74b2832dd`. The stable patch ID is `7de6bcf8f29e99a244e02e4e7c12230e3e790a23`, the same as for the previous head. |
| Snapshot | 2026-12-02; remote head and base rechecked unchanged before publication |
| Previous reviews | [round 1](../code-review-pr8838/report.md) (`43ad462780`), [round 2](../code-review-pr8838-round2/report.md) (`0db6b0d5f3`) |
| Coverage | [coverage.md](coverage.md) |
| Evidence | [evidence/](evidence/) |

## Changed paths

| Path | Change (merge base to head) |
|---|---|
| `src/storage/heap_file.c` | Same hunks as round 2, at shifted line numbers. `heap_midxkey_get_oos_extra_size()` reads both VOT entries through `heap_recdes_get_var_offset_pair()`, and the unit-test bridge is added. |
| `src/transaction/locator_sr.c` | Same hunks as round 2. `locator_fixup_oos_oids_in_recdes()` uses the shared reader and fails with `ER_HA_GENERIC_ERROR` on a malformed table. |
| `unit_tests/oos/test_oos_server.cpp` | Same hunks as round 2: three VOT-bound tests, the guard-page copy and the 4-byte offset replica test. |

## Confirmed findings

None.

## Rebase check

The [rebase evidence](evidence/rebase-identity.txt) shows these facts:
- `git range-diff` maps `43ad462780` to `7f15c71249` and `0db6b0d5f3` to
  `b486a53143`, both with `=`.
- The stable patch ID of the full PR patch is
  `7de6bcf8f29e99a244e02e4e7c12230e3e790a23`, at both the old and the new head.
- The raw patches differ only in `index` lines and hunk line numbers.

The [base-move evidence](evidence/base-move-check.txt) compares the old base
`7bfcaf7c8c` with the new base `fc874e82ad`. These definitions are textually
identical in both bases:
- in `heap_file.c`: `heap_recdes_get_var_offset_pair`,
  `heap_recdes_has_valid_header`, `heap_recdes_read_var_offsets`,
  `heap_midxkey_get_oos_extra_size`, `heap_midxkey_key_get`,
  `heap_midxkey_key_generate`, `heap_midxkey_get_value`,
  `heap_attrvalue_point_variable` and `heap_recdes_get_oos_refs`
- in `locator_sr.c`: `locator_fixup_oos_oids_in_recdes` and its caller
  `xlocator_repl_force`

These files are also unchanged between the two bases:
- `src/base/object_representation.h`
- `src/base/object_representation_constants.h`
- `unit_tests/oos/test_oos_server.cpp`

The `develop` changes to `locator_sr.c` are in unrelated functions:
- a comment in `locator_add_or_remove_index_internal`
- the CBRD-28426 page-release changes in
  `locator_lock_and_get_object_with_evaluation` and
  `locator_mvcc_reeval_scan_filters`

The new base therefore cannot change the behavior that the previous rounds
established for this PR.

## Safety facts carried forward

The PR's content and its dependencies are unchanged, so the safety facts of
the [round 1 review](../code-review-pr8838/report.md) still apply.
- **S1, NULL/OOS equivalence:** the macro probe found 663,679,104 cases with 0
  mismatches.
- **S2, bounds:** the reader rejects a record before it reads past
  `recdes->length`.
- **S3, no false rejection:** the bound model found 572,400 well-formed cases
  with 0 false rejects.
- **S4, midxkey sizing:** the head returns the same size as the base.
- **S5, representation:** both callers index the table with the record's own
  representation, as before.
- **S6, HA error propagation:** the new error follows the same path as its
  sibling errors.
- **S7, concurrency and recovery:** not applicable.

The [round 2 review](../code-review-pr8838-round2/report.md) showed that the
three VOT tests SIGSEGV on the base function bodies and pass on the head.
Neither those bodies nor the tests have changed since.

## Pre-existing issue on the new base (not attributed to this PR)

`develop` at `fc874e82ad` does not compile two OOS unit-test sources when
`UNIT_TEST_OOS=ON` ([build log](evidence/build-head-keepgoing.txt)):
- `unit_tests/oos/test_oos_vacuum_server.cpp:1243`
- `unit_tests/oos/test_oos_real_vacuum_server.cpp:1048`, `:1096` and `:1431`

These calls pass five arguments to `heap_alloc_new_pages()`. CBRD-27761 (#8251,
`f4c1a82107`) added a sixth parameter, `cubstorage::bestspace *`, to that
function in `src/storage/heap_file.h:878`.

This PR does not touch either test file or `heap_file.h`. The PR's base and
head have the same text for all three files. When this review was written,
`origin/develop` had no fix. The break belongs to a separate `develop` fix and
does not count as a finding for this PR.

## Verification

All head checks ran in `/home/vimkim/gh/cb/CBRD-27874-pr-8838`, a clean review
checkout at `b486a53143`, with the `debug_gcc` preset and `UNIT_TEST_OOS=ON`.

| Check | Command | Result |
|---|---|---|
| Build the head | `just build-and-install`, then `cmake --build --preset debug_gcc -- -k 0` | Only the two pre-existing `develop` test objects failed. Every other target built, including `libcubrid` and `test_oos_server`. |
| Install the head | `just install` | Passed |
| OOS suite on the head | `ctest --no-tests=error -R oos -E '^test_oos_vacuum_server$\|^test_oos_real_vacuum_'` | **73 of 73 passed**, exit 0 ([summary](evidence/ctest-oos-head-summary.txt)) |
| The PR's tests | `ctest --no-tests=error -R '^test_oos_server$' --verbose` | `ReplicaFixupRejectsTruncatedVariableOffsetTable`, `ReplicaFixupHandlesFourByteVariableOffsetTable` and `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds` all passed. `[  PASSED  ] 44 tests` ([log](evidence/ctest-oos-server-verbose.txt)). |

Notes:
- **Excluded tests.** `test_oos_vacuum_server` and the six
  `test_oos_real_vacuum_*` tests have no binary because of the pre-existing
  build break. They exercise OOS vacuum, not the PR's code paths.
- **Cleanup.** The test-database fixture ran through the suite's own scripts.
  This worktree's `cub_master`, which the ctest run had started, was stopped
  with `cubrid service stop` in this worktree's environment.

Not run:
- a base-body SIGSEGV replay at this base (done in round 2, and the inputs are
  unchanged)
- an AddressSanitizer build
- an end-to-end HA replication run with 4-byte-offset OOS rows
- `cubrid-static-check`

## Coverage and budget

- **Reviewers:** no specialist agents were launched for this round.
  - The PR content is unchanged, and the dependencies of the changed code are
    unchanged in the new base.
  - The coordinator checked the rebase identity and the base movement, and ran
    the build and tests.
- **Mode:** bounded by default. No hard cap was enforced.
- **Measured usage:** coordinator usage is unknown, and no subagent tokens were
  used.
- **Dropped candidates:** none. The `develop` build break is recorded as a
  pre-existing issue outside the PR.
