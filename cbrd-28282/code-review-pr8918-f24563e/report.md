# Code review: CUBRID/cubrid#8918 and CUBRID/cubrid-testcases#4686 (CBRD-28282)

**Goal:** review the engine fix for CBRD-28282 (an index range scan returns wrong rows when the scan's upper key equals the lower fence key of a prefix-compressed leaf), together with its paired testcase PR.

**Result:** `no-confirmed-findings` for both PRs. The one-line change makes the compressed-leaf comparison give the same result as comparing with the decompressed key, in every case. It changes behavior only where the old code returned a wrong `DB_EQ`. On a debug build, the new testcase passes at head and fails at base, as the PR states. 807 index-versus-heap differential queries at head found no mismatch; the same probes catch the defect at base.

**Follow-up review required:** no. Coverage of the remaining gap (a partial string-key sweep) rests on a complete source argument, and no material unproven safety fact remains.

## Snapshot

| | Engine PR | Testcase PR |
|---|---|---|
| PR | [CUBRID/cubrid#8918](https://github.com/CUBRID/cubrid/pull/8918) (author `hornetmj`) | [CUBRID/cubrid-testcases#4686](https://github.com/CUBRID/cubrid-testcases/pull/4686) (`cubrid-tc-sync-bot`) |
| Base | `7787117b31720f9fe538a98c648a2424bacdfd87` (`develop`) | `434c7f48817c6c25ee6260146a5dcc942a5ed358` (`develop`) |
| Head | `f24563e13f310d2c716d963c40c953179daaa655` | `eedf22485d5c199d7095e65ef131a2e10286b1a9` |
| Merge base | `7787117b31720f9fe538a98c648a2424bacdfd87` | `434c7f48817c6c25ee6260146a5dcc942a5ed358` |
| Changed paths | `src/storage/btree.c` (+4/−1) | `sql/_13_issues/_26_2h/cases/cbrd_28282.sql` (+42), `.../answers/cbrd_28282.answer` (+65) |

Comparison: `git diff 7787117b31720f9fe538a98c648a2424bacdfd87 f24563e13f310d2c716d963c40c953179daaa655`. Reviewed on 2026-12-09. Both heads were rechecked as unchanged before publication.

## The change

[`btree_range_scan_compare_upper_key()`](https://github.com/CUBRID/cubrid/blob/f24563e13f310d2c716d963c40c953179daaa655/src/storage/btree.c#L21784-L21817) compares the range's upper key with a leaf key. On a compressed leaf it first compares the upper key with `bts->common_prefix_key`, which is the whole lower fence key in slot 1. It then compares the leaf key's remaining columns only if the first difference lies after the prefix (`start_col >= common_prefix_size`).

`pr_midxkey_compare_resolved()` writes `*start_colp` only when the result is not `DB_EQ` ([object_primitive.c:8015-8021](https://github.com/CUBRID/cubrid/blob/f24563e13f310d2c716d963c40c953179daaa655/src/object/object_primitive.c#L8015-L8021)). So when the upper key equalled the fence key, `start_col` stayed 0, the second comparison was skipped, and every key of that leaf compared as equal to the upper key. The PR adds `c == DB_EQ ||` to the condition.

## Safety facts and effects outside the diff

| ID | Safety fact | Owner | Evidence |
|---|---|---|---|
| S1 | The new branch runs only where the old code returned `DB_EQ`. After a first-compare EQ, `start_col == 0 < common_prefix_size`, so the old predicate was always false; the non-EQ, `DB_UNK`, and uncompressed paths are unchanged. | semantics, callers (independent) | Level 3. The coordinator re-read `object_primitive.c:8015-8021` and `btree_node_get_common_prefix` (`0 < prefix < precision`, btree.c:18195-18198). |
| S2 | When the upper key equals the fence key, its prefix columns are byte-identical to every leaf key's prefix, because decompression copies the fence's prefix bytes (`pr_midxkey_add_prefix`). Comparing from column `common_prefix_size` therefore equals the uncompressed comparison. | semantics | Level 3 path argument; level 4 through the differential probes. |
| S3 | Partial upper keys (`a = 1`, `a <= 1` on `(a, b)`, or a 2-of-3-column key) carry a min/max sentinel, so they never compare EQ with a fence and never enter the new branch. Upper keys always have `ncolumns == precision` (`btree_coerce_key`, assertion in `btree_prepare_bts`), so the second compare cannot read past them. | semantics, callers (shared question) | Level 3 from both reviewers independently; level 4 through the static partial-key and 3-column probes (0 mismatches). |
| S4 | Both consumers — the per-key check in `btree_apply_key_range_and_filter()` and the per-leaf decision `btree_range_scan_find_upper_key_end()` via `_at_slot` — take the result of the same function, and the cached per-leaf decision is cleared on every leaf change and unfix (`COMMON_PREFIX_PAGE_SIZE_RESET`). They cannot disagree within a leaf visit. | callers | Level 3. |
| S5 | Descending scans only negate the final result, after both compares, and skip `DB_UNK`. | semantics, callers | Level 2; level 4 through the descending probes. |
| S6 | The comparison runs under the scan's read latch on the leaf. Writers need a write latch to change fences or the prefix, and each unfix resets the prefix. The patch adds no new state and no new read of `common_prefix_key`. | callers | Level 3. |
| S7 | `btree_find_foreign_key()` also reaches this comparison through a `GE_LE` range scan. It benefits from the fix: on the old code it could report a child row that does not exist. | callers | Level 2 (source only; not exercised). |

Performance: the extra comparison happens only when the upper key equals the lower fence of the leaf being scanned, at most once per scan's final leaf. That is a source argument, not a measurement, and it is not material.

The defect is old. The compare pattern came with CBRD-25036 (`a5cbf3e591`), inline in `btree_apply_key_range_and_filter`. CBRD-28141 (`a617e19b79`) moved it into this helper and added the per-leaf decision, so one fix now covers both consumers.

## Verification

| Check | Revision / configuration | Result | Evidence |
|---|---|---|---|
| New TC `cbrd_28282.sql`, native testkit (`cubrid-test-sql-run`) | head `f24563e13f`, `debug_gcc_nounit`, TC `eedf22485d` | **PASS**: verify exit 0, total 1 / fail 0; `.result` byte-identical to the answer (coordinator `cmp`) | verifier `tc-run/` |
| Same TC | base `7787117b31`, `debug_gcc_nounit` | **NOK** as reported: Cases 1/2 give `16` instead of `0`; Case 3 gives an extra `4471`; Case 4 drops 4 / 2 / 4 rows | verifier `tc-run-base/answer-vs-result.diff` |
| Differential probes: index scan versus `using index none`, signature `count*1e9+sum(b)`, swept over every key value; tables `t(a,b)`, `t3(a,b,c)`, `ts(varchar,varchar)` | head, client-server plus an SA cross-check | **0 mismatches in 807 queries** across fresh data (375 files), dead keys pinned by an open snapshot (202), after vacuum (199), and after deleting half the keys with leaf merges (26), plus SA (5) | verifier `sweeps/*.summary` |
| Same probe families | base | 10 / 186 and 11 / 12 files mismatch: the descending families and the families that filter out the upper key | verifier `sweeps/base_*.summary` |
| `b = v` on deleted values (10 values; index, descending index, heap) | head, at the dead-key, vacuumed, and merged stages | 0 rows in every case | verifier `31-`, `34-`, `37-*-explicit-eq-deleted.out` |
| `cubrid-tc-rules-check --branch pr4686 --base 434c7f4` | TC head `eedf22485d` | PASS: 0 errors, 2 commit-subject warnings, exit 0 (coordinator replay) | run dir `tc-pr-4686/rules-check-replay.txt` |
| Expected answer values recomputed from SQL semantics | TC head | All 15 blocks match | callers `tc-expected-values.txt` |

Build notes:
- The `debug_gcc` preset failed to compile `unit_tests/oos/test_oos_real_vacuum_server.cpp` and `unit_tests/oos/test_oos_vacuum_server.cpp`: their `heap_alloc_new_pages` calls have too few arguments.
- These files are unchanged by the PR and carry the same calls at base `7787117b31`. The break is pre-existing on `develop` and unrelated to this PR.
- The verifier used `debug_gcc_nounit` (Debug, assertions on).

## Confirmed findings

None.

## Minor notes (non-blocking)

- **TC-1 (P3).** Cases 3 and 4 depend on `b = 4468` being the lower fence of a compressed leaf, and they do not force the index.
  - They cannot fail spuriously, because their answers are correct for any layout. But after a page-size or split change they may pass without exercising the defect.
  - Cases 1 and 2 sweep every key with a forced index and stay layout-independent; the header comment says so.
  - If the author wants, Cases 3 and 4 could add `using index i_t_ab(+)` to match.
- **TC-2 (nit).**
  - The names `t` and `i_t_ab` do not use the issue-suffix convention of sibling TCs (for example `t_28551`).
  - The two TC commit subjects do not start with `Add sql testcase for` (rules-check warning only).
- **Info (pre-existing, not this PR).** If the first comparison returns `DB_UNK` at a column at or after the prefix, `pr_midxkey_compare_resolved` still writes `start_col`. The second comparison then overwrites `DB_UNK`, possibly leaving an error set while returning a result.
  - Reaching it needs an internal domain mismatch, which normal SQL does not produce.
  - The PR neither introduces nor worsens it. Source-only, level 2.

## TC PR #4686

- **Placement and format.**
  - `sql/_13_issues/_26_2h/` exists on `develop` and uses `cbrd_<num>.sql` naming.
  - The header gives the issue, the summary, and `Coverage:`, and its lines match the four `evaluate` labels.
  - The file has no trailing whitespace and no CR.
- **Detection.**
  - Case 1's `i.b <> o.b` filters out the key that equals the upper key, and Case 2's `use_desc_idx` forces a descending scan. Each exposes one branch of the defect, and the base run confirms both (`16` wrong ends each).
- **Determinism.**
  - Row values depend only on `rownum`.
  - Every result is an aggregate or has `ORDER BY`.
  - `db_class` cubed exceeds 18000 rows, the same idiom as `cbrd_28551`.
- **Cost and cleanup.**
  - The test runs in a few seconds: 18000 inserts and two sweeps of about 6000 correlated index scans.
  - The table is dropped at the start and at the end.
- **No `.answer_cci` needed.** The PR reports `sql_by_cci` OK on CI; this review did not rerun CCI.

## Coverage and limits

See [coverage.md](coverage.md).

- **String table.** The string table `ts` was swept only for `a` groups 0 and 1, with partial sweeps after the deletes; group 2 was dropped for time. The int and 3-column tables were swept completely at every stage, and S2's argument does not depend on the column type.
- **Not exercised:** concurrent DML during scans, the FK consumer (S7), index skip scan with a NULL first column, and CCI.
- **No CI rerun.** The PR body reports CI at this head:
  - `test_sql`, `test_medium` and `test_shell` pass.
  - `test_sql_by_cci` fails on `join_orderby_skip.sql`, which the author attributes to #8863; the answer is fixed in TC `develop` `9edad6990`.
  - `Check TC PRs` fails on the TC Merge Gate.
  - This review did not re-attribute those failures.
- **Environment note.** During the run, another session's commit `a1dc74c` to `my-cubrid` `stow/cubrid/.envrc` revoked direnv approval for this review worktree. The verifier continued with the initialized `.cub-workenv/env.sh` and did not run `direnv allow`.

## Dropped candidates

| Reviewer | Candidates | Disposition |
|---|---|---|
| semantics | H2 (no-op overlap), H3 (compressed path differs from uncompressed), H5 (prefix bytes differ under collation), H6 (same flaw elsewhere), partial-key over-read | All disproven by path argument (level 2–3). H5 is a property of compression itself, not of this PR. |
| callers-tc | stale prefix or latch race, cached-decision inconsistency, extra-compare hot loop, another `common_prefix_key` reader relying on the old shortcut | All disproven (level 2–3). |
| verifier | none | 12 head "FAIL" lines in `p0rest` were `ts` sweeps killed for time (rc 143, no result), not mismatches (coordinator check). |

## Budget

- **Mode:** bounded (no explicit user budget); no hard cap was enforced.
- **Agents:** 3 Claude Code subagents plus the coordinator, with no retries.
  - semantics (opus): about 6 minutes, 120k tokens.
  - callers-tc (sonnet): about 14 minutes, 279k tokens.
  - verifier (sonnet): about 79 minutes against a 75-minute target, a slight overshoot; 255k tokens.
- **Coordinator usage:** not measured.

## Artifacts

- Local run directory: `~/.local/state/cubrid-code-review/runs/pr-8918-f24563e13f/` (manifest, reviewer reports, verifier evidence).
- Retained TC attempt directories: `/home/vimkim/tk/pr8918-head-1`, `/home/vimkim/tk/pr8918-base-1`.
