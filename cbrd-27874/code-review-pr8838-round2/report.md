# Code review: PR #8838 (CBRD-27874) at `0db6b0d5f3`

**Goal:** Review [CUBRID/cubrid#8838](https://github.com/CUBRID/cubrid/pull/8838),
"[CBRD-27874] Check VOT bounds in OOS key sizing and replica OID fixup", at
pinned head `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56`.

**Result:** No confirmed defect, and no open suggestion.
- The new head adds one test-only commit on top of the previously reviewed head
  `43ad462780`. The source under `src/` is byte-identical to that head
  (`git diff --quiet 43ad462780 0db6b0d5f3 -- src`).
- The commit resolves both non-blocking suggestions of the
  [previous review](../code-review-pr8838/report.md) (M-1 and M-2).
- A base-source build of the new tests shows that they now detect the original
  out-of-bounds reads without a sanitizer: all three tests die with SIGSEGV on
  the base function bodies and pass on the head.

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Follow-up review required | **no**. All planned coverage finished, and no material unverified risk remains. |
| Confirmed findings | P0 0, P1 0, P2 0, P3 0 |
| Minor suggestions | none open (M-1 and M-2 of the previous review are resolved) |
| Repository | `CUBRID/cubrid` |
| Comparison | PR merge base to head: `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` |
| Delta since previous review | `git diff 43ad462780e7167754ea6423d7a667c81904727c 0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` (only `unit_tests/oos/test_oos_server.cpp`, +187/-38) |
| Base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Merge base | `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5` |
| Head | `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56` |
| Patch SHA-256 | full `f0a665c036c952af4e5c548045c6cf4b944299e614ebcb2dc0b5970b72af9830`, delta `393e62d6423ccfed8a093620193a42c63fc8b87c61c0b53edc6970222e0160a2` |
| Snapshot | 2026-12-01; remote head and base rechecked unchanged before publication |
| Coverage | [coverage.md](coverage.md) |
| Evidence | [evidence/](evidence/) |

## Changed paths

| Path | Change (merge base to head) |
|---|---|
| `src/storage/heap_file.c` | Unchanged since `43ad462780`. `heap_midxkey_get_oos_extra_size()` reads both VOT entries through `heap_recdes_get_var_offset_pair()`, and the unit-test bridge is added. |
| `src/transaction/locator_sr.c` | Unchanged since `43ad462780`. `locator_fixup_oos_oids_in_recdes()` uses the shared reader and fails with `ER_HA_GENERIC_ERROR` on a malformed table. |
| `unit_tests/oos/test_oos_server.cpp` | Changed in this round, as described below. |

The test changes in this round:
- `build_replicated_heap_recdes()` and its read-back helpers take an offset
  size, either `OR_SHORT_SIZE` or `OR_INT_SIZE`.
- A new `guarded_record_copy` class places each truncated record so that it ends
  where a `PROT_NONE` page begins (Linux).
- A new test, `ReplicaFixupHandlesFourByteVariableOffsetTable`, covers the
  4-byte offset table.
- The midxkey test comment no longer claims a value read that the test does
  not perform.

## Confirmed findings

None.

## Resolution of the previous suggestions

**M-1 (4-byte offset VOT replica fixup untested): resolved.**
`ReplicaFixupHandlesFourByteVariableOffsetTable` builds a record with an
`OR_OFFSET_SIZE_4BYTE` table and two OOS stubs. It checks three things:
- The truncated lengths `header + 4 + 2` and `header + 4` are rejected with
  "malformed variable offset table", and no byte is written.
- The fixup rewrites both OIDs and identity stamps and keeps the full lengths
  1000 and 1001.
- `heap_recdes_get_oos_refs()` reads the rewritten stubs back as chain
  references.

The test passes on the head. On the base function bodies it dies with SIGSEGV,
because the old code read the second table entry past the guarded record end.

**M-2 (midxkey truncation assertions blind without a sanitizer): resolved.**
Each truncated copy now ends at a guard page. On the base function bodies,
`MidxkeyOosExtraSizeChecksVariableOffsetTableBounds` and
`ReplicaFixupRejectsTruncatedVariableOffsetTable` both die with SIGSEGV. On the
head, both pass. The incorrect comment is corrected.

## Review of the test delta

| ID | Concern checked | Evidence | Result |
|---|---|---|---|
| T1 | `guarded_record_copy` lifetime and failure paths | The `mmap` failure sets `m_mapping = nullptr`. The length bound and `mprotect` failure return with `ok () == false`, and the destructor still unmaps. Copy and assignment are deleted, so the class cannot double-unmap. Callers `ASSERT_TRUE (copy.ok ())`. | Correct |
| T2 | Guard placement | `data = mapping + page_size - length`, and the second page is `PROT_NONE`. The first byte past the record therefore faults. | Correct. Proven by the base SIGSEGV runs. |
| T3 | Record alignment in guarded copies | Truncated copies can start at 2-byte-aligned addresses, for example `page_end - 14`. Production heap records are aligned, but x86-64 and AArch64 tolerate these unaligned integer loads, and only the unit test sees them. | Not a defect |
| T4 | 4-byte builder layout | The `OR_VAR_TABLE_SIZE_INTERNAL (n_variables, OR_INT_SIZE)` table size, the `OR_OFFSET_SIZE_4BYTE` flag and `OR_PUT_INT` entries match what the readers expect. `ASSERT_EQ (OR_GET_OFFSET_SIZE (recdes.data), OR_INT_SIZE)` guards the flag. | Correct. The test passes. |
| T5 | Truncated 4-byte lengths hit the pair bound | `table_bytes` is 6 or 4, so `table_bytes / 4 - 2 < 0 = location` and the record is rejected | Correct |
| T6 | Shared `thread_p->oos_oids` state between helpers and tests | The helper sets and clears it. The 4-byte test clears it through `scope_exit`. | Correct |
| T7 | Non-Linux path | It falls back to an exact-size `std::vector` copy, as the previous test did | Acceptable |

## Safety facts carried forward

The source is identical to the previously reviewed head, so the
[previous review](../code-review-pr8838/report.md) safety facts still apply.
- **S1, NULL/OOS equivalence:** the macro probe found 663,679,104 cases with 0
  mismatches.
- **S2, bounds:** the reader rejects a record before reading past
  `recdes->length`.
- **S3, no false rejection:** the bound model found 572,400 well-formed cases
  with 0 false rejects.
- **S4, midxkey sizing:** the head returns the same size as the base.
- **S5, representation:** both callers index the table with the record's own
  representation, as before.
- **S6, HA error propagation:** the new error follows the same path as its
  sibling errors.
- **S7, concurrency and recovery:** not applicable.

This round adds execution evidence for S2 and for the newly supported 4-byte
replica fixup (the earlier M-1 risk). The source argument for that path is
now backed by a passing test.

## Verification

All head checks ran in `/home/vimkim/gh/cb/CBRD-27874-pr-8838`, which is clean at
`0db6b0d5f3`, with the `debug_gcc` preset and `UNIT_TEST_OOS=ON`.

| Check | Command | Result |
|---|---|---|
| Build and install the head | `just build-and-install` | Passed |
| Full OOS suite on the head | `ctest --no-tests=error -R oos --output-on-failure` | **73 of 73 passed**, exit 0 ([summary](evidence/ctest-oos-head-summary.txt)) |
| New and changed tests on the head | `ctest --no-tests=error -R "^test_oos_server$" --verbose` | `ReplicaFixupRejectsTruncatedVariableOffsetTable`, `ReplicaFixupHandlesFourByteVariableOffsetTable` and `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds` all OK; `[  PASSED  ] 44 tests` ([log](evidence/ctest-test-oos-server.txt)) |
| Do the tests detect the original defect? | A disposable worktree at the head with the `heap_file.c` and `locator_sr.c` function bodies reverted to the base. Only the unit-test bridge was kept ([diff](evidence/basecheck-src.diff)). Build: `cmake --build ... --target test_oos_server`. Then each test ran with `--gtest_filter`, against the base-check `libcubrid.so` (resolution recorded with `ldd`). | All three tests **SIGSEGV (exit 139)** on the base bodies and pass (exit 0) on the head ([log](evidence/base-vs-head-new-tests.txt)) |

Notes on the verification:
- **Invalid first attempt.** The first base-check run passed all three tests,
  but the environment's `LD_LIBRARY_PATH` had loaded the head's installed
  `libcubrid.so` instead of the binary's RUNPATH copy. That run was discarded,
  and the rerun recorded the resolved library for each binary.
- **Unrelated build failure.** The full base-check build failed only while
  linking `cub_manager` (`libevent.a`: undefined `sysctl`), which is unrelated to
  this PR. The `test_oos_server` target built successfully.
- **Cleanup.** The disposable worktree was removed. The test-database fixture
  was set up and cleaned with the suite's own scripts. A `cub_master` left by
  the ctest runs was stopped through this worktree's environment.

Not run:
- an AddressSanitizer build (no longer needed for these tests)
- an end-to-end HA replication run with 4-byte-offset OOS rows
- `cubrid-static-check`

## Coverage and budget

- **Reviewers:** no specialist agents were launched for this round.
  - The source under `src/` is unchanged from `43ad462780`. Two reviewers
    (opus systems-storage, sonnet concurrency-recovery-ha) reviewed that source
    in the [previous review](../code-review-pr8838/), and both answered "no
    regression" to the shared challenge.
  - The delta is one test file. The coordinator reviewed it directly and
    executed it against both the head and the base bodies.
- **Mode:** bounded by default. No hard cap was enforced.
- **Measured usage:** coordinator usage is unknown, and no subagent tokens were
  used in this round.
- **Dropped candidates:** none. T3 (alignment) was rejected as not a defect.
