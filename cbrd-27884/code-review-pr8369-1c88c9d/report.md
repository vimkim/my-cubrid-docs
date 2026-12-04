# Code review: CUBRID/cubrid#8369 (CBRD-27884): one LOB copy helper for the heap attribute writers

- **Request:** `cubrid-pr-flow` review gate, attempt 1, at the pinned head. Covers the engine diff and the linked TC PRs.
- **Result:** within the inspected scope, no P0–P3 defect is confirmed. The helper is token-for-token the same as both removed blocks. The only residual difference is where two local declarations sit. Both call sites map every helper failure to the same `S_ERROR` as before. `heap_file.c` compiles cleanly for the server and SA targets, and `cubrid-static-check` reports 0 new findings. Three non-blocking suggestions remain (S1–S3).

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Blocking | 0 |
| Non-blocking suggestions | 3 (S1–S3) |
| Follow-up review required | **no** |

**Why no follow-up is required:**
- The single changed path has an owner and a terminal result.
- The decisive safety fact is mechanical: the helper body equals each removed block. Two reviewers and the coordinator each confirmed it with an independent token comparison.
- The helper compiles with no warnings.
- The runtime OOS unit test was not run (see Coverage). Behavior preservation does not depend on it.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8369](https://github.com/CUBRID/cubrid/pull/8369) (head `vimkim/cubrid:CBRD-27881-oos-lob-copy`, base `develop`) |
| base_sha | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` |
| head_sha | `1c88c9da614efc872aef03eac48c43f8a2e58639` |
| merge_base_sha | `a76b0c0f689b3148eb70d63901817872bfbdd3ce` (the head merges develop at the base) |
| Comparison | `git diff a76b0c0f689b3148eb70d63901817872bfbdd3ce 1c88c9da614efc872aef03eac48c43f8a2e58639` |
| Patch | 1 file (`src/storage/heap_file.c`), +64/−75, sha256 `8d375faa0a2565db0a797f4d41e0e745ded6681df979be842d26cb9a3de7dc6c`. No renames, binaries, or submodules. |
| Snapshot time | 2026-12-04 KST. Base and head were rechecked as unchanged before publication. |
| TC PRs | [CUBRID/cubrid-testcases#3991](https://github.com/CUBRID/cubrid-testcases/pull/3991) (0 files) and [CUBRID/cubrid-testcases-private-ex#4700](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4700) (0 files) |

## What changed

- New static [`heap_attrvalue_copy_lob`](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15177-L15237). It performs, in the original order:
  1. `heap_get_class_name`
  2. `heap_get_class_hfid`
  3. building the LOB path prefix
  4. swapping in the class-name `meta_data`
  5. `db_elo_copy_with_prefix`
  6. freeing and restoring the `meta_data`
  7. `value->state = HEAP_WRITTEN_LOB_ATTRVALUE`
  8. installing the copied ELO on success

  It returns `NO_ERROR` or `ER_FAILED`.
- [`heap_attrinfo_dbvalue_to_recdes`](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15257-L15274) and [`heap_attrinfo_transform_variable_to_disk`](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15878-L15895) keep their guard, `assert` and NULL-ELO `return S_SUCCESS`. They call the helper and turn any non-`NO_ERROR` result into `S_ERROR`.

## Confirmed findings

None.

## Non-blocking suggestions (minor, not defects)

- **S1 (hardening).** The helper's header says the value "holds a non-NULL ELO". It then dereferences `elo_p->meta_data` ([L15199-L15210](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15199-L15210)) with no `assert (elo_p != NULL)`. Both current callers check for NULL first, so nothing is reachable today. An assert would protect a future caller. Raised independently by both reviewers.
- **S2 (PR description).** Remarks says that when a BLOB/CLOB ELO is NULL, `heap_attrinfo_transform_variable_to_disk` ends "남은 컬럼을 쓰지 않고". That is inaccurate. The function writes one column, and its caller loop [`heap_attrinfo_transform_columns_to_disk`](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15962-L15982) continues with the next column on `S_SUCCESS`.
  - What is skipped is only this column's value write. Its offset was already written, so the column is stored with zero length.
  - This matches the code before CBRD-26361, which used `continue;` at the same point (`aa7e471638^`).
  - Suggest correcting the remark. No code change is needed.
- **S3 (test coverage).** `OosSqlDeferredWrite.LobPreparationPreservesSourceAndDestinationValues` exercises the OOS call site (`dbvalue_to_recdes`) on the happy path. No unit test directly asserts any of these:
  - the inline call site
  - a helper error path
  - that no second LOB file is created across an `S_DOESNT_FIT` retry

  The base had no such coverage either, so this is optional for a refactor.

## Safety facts and effects outside the diff

| # | Safety fact | Owner | Evidence | Level |
|---|---|---|---|---|
| SF1 | The helper body matches each removed block token for token. The residual is the scope of `HFID hfid; char lob_path_prefix[PATH_MAX];` and the spelling of the class-OID address. | systems, lob, coordinator | Coordinator token diff (below); `tok.py` from reviewer-lob | 4 (mechanical) |
| SF2 | Every helper failure (class name lookup fails or returns NULL, hfid lookup fails, copy fails) leaves the same frees and `value->state` as before, and the caller returns `S_ERROR`. | systems | [L15201-L15226](https://github.com/CUBRID/cubrid/blob/1c88c9da614efc872aef03eac48c43f8a2e58639/src/storage/heap_file.c#L15201-L15226), callers L15270, L15891 | 3 |
| SF3 | `elo_p` in the helper is the pointer the caller checked. `db_get_elo` is a pure accessor, and nothing changes `dbvalue` in between. | systems, lob | `src/compat/dbtype_function.i:505` | 3 |
| SF4 | `&class_oid` (a by-value parameter) and `&attr_info->class_oid` live for the whole call and are not retained. Callee prototypes take `const OID *`. | systems, lob | `heap_file.h:565,732` | 3 |
| SF5 | The double-copy guard holds. `HEAP_WRITTEN_LOB_ATTRVALUE` is set at the same point, before the error return. The `S_DOESNT_FIT` retry loop and the OOS serialize paths re-enter only while the state is `HEAP_WRITTEN_ATTRVALUE`. | lob, systems | L15223; guards L15257, L15878; retry loop around L16160-L16190 | 3 |
| SF6 | No WAL, on-disk, HA or concurrency effect. No log record or RV index changes. The same dbvalue reaches `data_writeval`. The helper has no statics. | systems, lob | Source | 3 |
| SF7 | It compiles without warnings in both the server and SA targets. | coordinator | Build evidence below | 4 |

Performance: neutral to slightly better. reviewer-lob compiled base and head with `-O2 -fstack-usage`. The ~4 KB `PATH_MAX` frame moved out of `heap_attrinfo_transform_variable_to_disk`, which runs for every variable column: 4272 B became 80 B. It now sits in the out-of-line helper, entered only for BLOB/CLOB copies. This is a compiler-output model, not a benchmark.

## Coverage and verification

Full table: [coverage.md](coverage.md). Reviewers:
- **reviewer-systems (opus):** Systems, Recovery and HA.
- **reviewer-lob (sonnet):** Concurrency, Storage and performance.
- **Shared challenge**, put to both independently: is the change exactly behavior-preserving on every path? Both answered yes.

Their reports are in [reviewers/](reviewers/).

| Check | Command | Result |
|---|---|---|
| Token-level equivalence (coordinator replay) | normalize whitespace, comments and braces, map `class_oid`/`ER_FAILED` to each caller's form, then `diff` against the base blocks | Only the 4 declaration tokens differ ([evidence/token-diff.txt](evidence/token-diff.txt)) |
| Debug build of the head | `direnv exec . just configure-build` (preset `debug_gcc`, `UNIT_TEST_OOS=ON`) | `heap_file.c.o` built for `cubridsa` and `cubrid` with no warnings. The overall build exit was 1 because of an unrelated unit-test break (below). [evidence/build-summary.txt](evidence/build-summary.txt) |
| Static analysis | `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json <base> <head>` | 0 new cppcheck, clang-tidy or CPD findings. CCN fell by 3 in each caller; the new helper has CCN 5. [evidence/static-check.md](evidence/static-check.md) |
| Build the helper's unit test | `ninja bin/test_oos_sql_deferred_write` | exit 0 |
| Run the helper's unit test | `ctest -R test_oos_sql_deferred_write` | **Not run.** The fixture needs an installed `$CUBRID` and `CUBRID_DATABASES`. Install is blocked by the unrelated unit-test build break. |
| GitHub checks at the head | `code-style`, `cppcheck`, `license`, `pr-style` | pass. `gha-ci` was still running at review time. `Check TC PRs` fails by design while the TC PRs are open. |

**Pre-existing, unrelated:** with `UNIT_TEST_OOS=ON`, `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096,1431` call `heap_alloc_new_pages` with 5 arguments, but the prototype now takes 6 (`cubstorage::bestspace *`). The PR changes neither `unit_tests/` nor `heap_file.h`, so develop at `a76b0c0f68` has the same break. Default CI does not build these targets.

Limits:
- No runtime execution of the helper.
- Error paths (class name lookup, hfid lookup, copy failures) were checked by source only. They are equivalent by SF1.

### Linked TC PRs

Both `tc/pr-8369` PRs have 0 changed files. The rulebooks (`sql/AGENTS.md`, `sql/rules/*.md`, and the `shell/` equivalents at `origin/develop`) were read, but they leave nothing to judge with no TC change: no label, Coverage line, placement or answer file to check. A refactor with no behavior change needs no new TC. Per the personal policy, the TC PRs stay open until `/cubrid-pr-merge`.

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8369 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8369 (e8438f308e) vs origin/develop (merge-base 8cb80a6046)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 8369 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8369 (f8048f1501) vs origin/develop (merge-base c639862082)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
exit=0
```

The private-ex warning comes from the checker looking for the `sql/` rulebook in a `shell/` repository. It is not a rulebook breach, and with 0 files nothing was checked.

## Unverified risks and dropped candidates

- **Unverified risks:** none material.
- **Dropped or rejected:**
  - reviewer-systems: 0 defects. F1 became S1 and F2 became S2.
  - reviewer-lob: 0 defects. C1 merged into S1; C2 became S3.
  - Hypotheses rejected with source evidence: a dangling by-value OID pointer, a different ELO pointer, a double copy on retry, a changed error code or free order, a LOB file leak, a thread-safety change, and a performance regression.
- **Pre-existing behavior** (not attributed to this PR): in the OOS path, a NULL ELO leaves the payload empty, and `heap_attrinfo_serialize_oos_value` reports `ER_GENERIC_ERROR`. This is unchanged.

## Budget accounting

- **Mode:** bounded. No user budget, no hard cap enforced, and overshoot was possible.
- **Agents:** 2, with no retries:
  - reviewer-systems: 17 tool calls, about 66k subagent tokens.
  - reviewer-lob: 35 tool calls, about 112k tokens. Over its ~25-call target.
- **Coordinator:** usage not measured.
- **Provenance note:** reviewer-lob briefly created a stray `head.log` in the review checkout through a shell mistake. It reported removing it, and the checkout is clean.
