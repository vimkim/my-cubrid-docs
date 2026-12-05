# Code review: CUBRID/cubrid#8369 (CBRD-27884), round 2: one LOB copy helper for the heap attribute writers

- **Request:** `cubrid-pr-flow` review gate, attempt 2, at head `e6775d8697e72bedbc393f240af7ce20b2a68d2a`. The previous round at `1c88c9da61` ([report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27884/code-review-pr8369-1c88c9d/report.md)) found no defects and raised three non-blocking suggestions.
- **Result:** no confirmed defects. The only change the PR itself makes since round 1 is `assert (elo_p != NULL);`, which resolves round-1 suggestion S1. The other incremental commit merges develop and does not touch `heap_file.c` or the helper's callees. S2, a wording fix in the PR description, is still open and remains non-blocking. S3, optional tests, carries over as well.

## Verdict and follow-up

| Field | Value |
|---|---|
| Verdict | `no-confirmed-findings` |
| Confirmed findings | P0 0 / P1 0 / P2 0 / P3 0 |
| Blocking | 0 |
| Non-blocking suggestions | 2 open (S2, S3); S1 resolved |
| Follow-up review required | **no** |

Follow-up is not required for two reasons:
- The PR patch is the round-1 patch plus one line, shown mechanically.
- The added line is a debug-only assert whose condition every current caller already guarantees.

## Snapshot

| Item | Value |
|---|---|
| Repository | `CUBRID/cubrid`, PR [#8369](https://github.com/CUBRID/cubrid/pull/8369) (head `vimkim/cubrid:CBRD-27881-oos-lob-copy`, base `develop`) |
| base_sha | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| head_sha | `e6775d8697e72bedbc393f240af7ce20b2a68d2a` |
| merge_base_sha | `7c02f03bcbb62165edde8970b5f4dce16ea41f6a` |
| Comparison | `git diff 7c02f03bcbb62165edde8970b5f4dce16ea41f6a e6775d8697e72bedbc393f240af7ce20b2a68d2a` |
| Patch | 1 file (`src/storage/heap_file.c`), +65/−75, sha256 `bd05e067e04cbb5553d231955ae88b1393dfa261ac9d34a3faf9b5e2f69f7822` |
| Incremental range | `1c88c9da614efc872aef03eac48c43f8a2e58639..e6775d8697e72bedbc393f240af7ce20b2a68d2a`: `6f5d2a175a` (merge of develop) and `e6775d8697` (the assert) |
| Snapshot time | 2026-12-05 KST. Base and head were rechecked as unchanged before publication. |
| TC PRs | [CUBRID/cubrid-testcases#3991](https://github.com/CUBRID/cubrid-testcases/pull/3991) (0 files) and [CUBRID/cubrid-testcases-private-ex#4700](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4700) (0 files) |

## Incremental review

1. **`e6775d8697`** adds [`assert (elo_p != NULL);`](https://github.com/CUBRID/cubrid/blob/e6775d8697e72bedbc393f240af7ce20b2a68d2a/src/storage/heap_file.c#L15200) right after `elo_p = db_get_elo (dbvalue);` in `heap_attrvalue_copy_lob`.
   - It is correct. Both callers return `S_SUCCESS` on a NULL ELO before the call ([L15265-L15269](https://github.com/CUBRID/cubrid/blob/e6775d8697e72bedbc393f240af7ce20b2a68d2a/src/storage/heap_file.c#L15265-L15269) and [L15885-L15889](https://github.com/CUBRID/cubrid/blob/e6775d8697e72bedbc393f240af7ce20b2a68d2a/src/storage/heap_file.c#L15885-L15889)), so the assert cannot fire on current paths.
   - It does not change release builds.
   - It resolves round-1 S1.
2. **`6f5d2a175a`** merges develop (CBRD-28177, CBRD-28482, CBRD-28520). None of these touch the files that determine the helper's behavior: `heap_file.c`, `heap_file.h`, `db_elo.c` and `elo.c` are all unchanged. The changed lines of this PR's own patch match round 1 except for the assert ([evidence/patch-delta.txt](evidence/patch-delta.txt)).

No regression was found. Style suggestions were not re-raised.

## Confirmed findings

None.

## Non-blocking suggestions (minor, not defects)

- **S1 (resolved by `e6775d8697`):** add a non-NULL ELO assert.
- **S2 (open, PR description only):** the Remarks section still says that a NULL BLOB/CLOB ELO makes `heap_attrinfo_transform_variable_to_disk` end "남은 컬럼을 쓰지 않고". In fact the caller loop continues with the next column. Only this column's value is skipped and stored with zero length. Its size line also still says "64줄 추가"; the patch now adds 65. Suggest correcting the description.
- **S3 (open, optional):** no unit test directly covers any of these:
  - the inline call site
  - the helper's error paths
  - the absence of a double LOB copy across an `S_DOESNT_FIT` retry

## Safety facts

The round-1 safety facts SF1–SF7 ([previous report](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27884/code-review-pr8369-1c88c9d/report.md#safety-facts-and-effects-outside-the-diff)) still apply. The code they describe is unchanged apart from the assert. New this round:
- **SF8:** every caller guarantees the assert's precondition. Evidence level 3 (source).
- **SF9:** the develop merge leaves the helper's dependencies byte-identical. Evidence level 4 (a mechanical `git diff --quiet`).

## Coverage and verification

Full table: [coverage.md](coverage.md).

No reviewer agents were launched this round. The delta is one debug-only line, so the round-1 coverage by two independent reviewers (opus and sonnet) carries over.

| Check | Command | Result |
|---|---|---|
| Patch delta against round 1 | `diff` of the `+`/`-` lines of both PR patches | Only `+  assert (elo_p != NULL);` differs |
| Develop-merge isolation | `git diff --quiet 1c88c9da61 6f5d2a175a -- src/storage/heap_file.c src/storage/heap_file.h src/compat/db_elo.c src/object/elo.c` | No difference |
| Compile at the head (debug_gcc) | `ninja cubrid/CMakeFiles/cubrid.dir/__/src/storage/heap_file.c.o sa/CMakeFiles/cubridsa.dir/__/src/storage/heap_file.c.o` | exit 0. The only warnings are 2 bison grammar conflicts; none come from `heap_file.c`. |
| Static analysis | `cubrid-static-check --compile-db build_preset_debug_gcc/compile_commands.json 7c02f03bcb e6775d8697` | 0 new findings ([evidence/static-check.md](evidence/static-check.md)) |
| GitHub checks at the head | `code-style`, `cppcheck`, `license`, `pr-style` | pass. `gha-ci` was running at review time. `Check TC PRs` fails by design while the TC PRs are open. |
| Runtime OOS ctest | — | Not run, for the same reason as round 1 (an unrelated develop unit-test build break blocks install) |

### Linked TC PRs

Both `tc/pr-8369` PRs still have 0 changed files. With no TC change there is no label, Coverage line, placement or answer file to judge against the `sql/` or `shell/` rulebook. A refactor that does not change behavior needs no TC. The TC PRs stay open until `/cubrid-pr-merge`.

```
$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases/develop --pr 8369 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8369 (d3452a39aa) vs origin/develop (merge-base c0e3b6aa90)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0

$ cubrid-tc-rules-check --repo ~/gh/cubrid-testcases-private-ex/develop --pr 8369 --base origin/develop --fetch
cubrid-tc-rules-check origin/tc/pr-8369 (f57f893bd2) vs origin/develop (merge-base 57e5665dbe)
sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
Format only: label truth, the bug path, placement, and known wrong results need a reviewer.
exit=0
```

The private-ex warning comes from the checker looking for the `sql/` rulebook in a `shell/` repository. It is not a breach, and 0 files were checked.

## Unverified risks and dropped candidates

None material. No new candidates were raised.

## Budget accounting

- **Mode:** bounded, with no hard cap enforced.
- **Agents:** 0 reviewer agents. Coordinator only, with usage not measured.
- **Reuse:** the build directory from round 1 was reused, with an incremental compile.
