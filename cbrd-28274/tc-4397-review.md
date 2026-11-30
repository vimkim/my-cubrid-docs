# Code review: CUBRID/cubrid-testcases#4397 (CBRD-28274, release/11.4 SQL TC)

**Goal:** review the release/11.4 SQL testcase `cbrd_28274` for the engine fix [CUBRID/cubrid#8690](https://github.com/CUBRID/cubrid/pull/8690). Check that its folder and content suit release/11.4 compared with the develop TC [#4371](https://github.com/CUBRID/cubrid-testcases/pull/4371), and that it fails before the fix and passes after it.

**Main result:** the TC does its job. On the pre-fix release/11.4 engine it fails in 8 of its 9 cases, and the control case matches. On the #8690 head it passes. The answers match hand arithmetic, and the files are byte-identical to #4371 in the same `_26_2h` folder. The only remark is a stale PR description.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. GitHub review: `APPROVE` with one non-blocking remark.
- **Follow-up review required:** no. A new review is needed only if the head moves.

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases#4397](https://github.com/CUBRID/cubrid-testcases/pull/4397), author hornetmj, base `release/11.4` |
| Head | `d44208d0806e021ba1e2039a47d17190ef7cd6a4` |
| Merge base | `c4884303d4fe4fffd8901bc941ec080323b89ab7` |
| Base tip at review | `dbdb2854800df13f87f32790d8b299e79e61923c` (`git merge-tree` clean, no other `cbrd_28274` file on release/11.4) |
| Comparison | `git diff c4884303d4fe4fffd8901bc941ec080323b89ab7 d44208d0806e021ba1e2039a47d17190ef7cd6a4` (patch sha256 `4c1623cc…ae4db71625`) |
| Changed paths | `sql/_13_issues/_26_2h/cases/cbrd_28274.sql` (+171), `sql/_13_issues/_26_2h/answers/cbrd_28274.answer` (+340) |
| Engine pre-fix | release/11.4 `065c452fe82724f12c78e136f90cb6c595cbbc49` (merge base of #8690) |
| Engine fixed | #8690 head `182431bea7e7af4b3d6f8d1f16dd7ac68bcda914` |
| develop TC | #4371 head `f286f3aa7858c115169b404444b5a53fbbc71f49` |

## Confirmed findings

None.

## Non-blocking remarks

| ID | Kind | Remark |
|---|---|---|
| N-1 | nit, PR text | The PR description is stale. It says the TC goes to `_25_2h` because "release/11.4에는 `_26_2h` 폴더가 없음", lists 7 cases, and reports "NOK — 답과 46줄 다름" for the old version. The diff puts the TC in `_26_2h` (release/11.4 has had it for a while, with 15 other cases), has 9 cases (overflow cases 8 and 9 were added), and the pre-fix run now differs in 31 of 115 statement results. Updating the description keeps the PR record accurate. The previous engine review recorded the same nit as N-3 ([pr-8690-delta-review.md](pr-8690-delta-review.md)). |

## Release/11.4 fit (folder and develop parity)

- **Folder.** `sql/_13_issues/_26_2h/` exists on release/11.4. Other 11.4 backports already use it, for example `9c4d9f68b` (CBRD-27963) and `692385148` (CBRD-27577). The first engine review's T1 (wrong `_25_2h` folder, [pr-8690-review.md](pr-8690-review.md)) is resolved by `d44208d08`. The same path on develop and 11.4 keeps the two TCs easy to compare.
- **Parity with develop.** The case and answer files are byte-identical to #4371 at `f286f3aa78` (`diff` on both files). This is right: the 11.4 answers come from the fixed 11.4 engine, and develop has the same expected values (develop fixed the bug through `heap_prepare_oos_record` in #7990).
- **Syntax.** Every statement used (multi-table `drop table if exists`, `connect by level` from `db_root`, `t__p__p` partition names, `using index none`, `add column … first/after`) runs on 11.4. The head run returns no error.

## TC content review

The TC runs 9 cases. Each changes the columns of a table, moves the rows, and checks the row count, sums, a value check, partition counts, and an index scan against a full scan.

| Case | What it covers | Value check catches NULL? |
|---|---|---|
| 1 | RANGE REORGANIZE after ADD ×2 / DROP, then merge back | yes (`is null` on all columns) |
| 2 | RANGE REMOVE PARTITIONING, old and new rows mixed | yes |
| 3 | HASH COALESCE 6→2 | yes |
| 4 | HASH REMOVE PARTITIONING, NOT NULL DEFAULT | `v` checked; `y` by sum and index count |
| 5 | LIST REORGANIZE after the key column moved | yes |
| 6 | RANGE REORGANIZE after ADD FIRST / AFTER | yes |
| 7 | control: plain table with old rows → partitioned | yes |
| 8 | overflow rows that shrink into a page after DROP ×10, then UPDATE/DELETE | yes |
| 9 | overflow rows that stay overflow (DROP ×1), REMOVE PARTITIONING | yes (`c2`, `c10` too) |

The greptile remark on the first head (a NULL value could pass the `<>` checks) was fixed in `d44208d08` by adding `is null` terms.

**Answers.** I recomputed every aggregate by hand, for example: Case 1 `sum(length(v))` = 9×2 + 90×3 + 101×4 = 692, `p00`/`p01` = 49/50. Case 2 `sum(id)` = 5050 + 2210 = 7260. Case 3 `sum(id)` = 330·331/2 = 54615, `sum(length(v))` = 1092 + 81 = 1173. Case 5 `sum(g)` = 10×(0+1+2+3+4) = 100, p00/p01 = 10/20. Case 6 `sum(n)` = 10×1830. Case 8 counts 4/5, then 9 updated, 1 deleted, 19 rows, `sum(length(v))` 51 − 2 = 49. Case 9 `sum(length(c10))` = 20×2048 (CHAR is padded). All match.

**Overflow cases.** 10 × `CHAR(2048)` makes a row of about 20 KB, which is larger than the 16 KB default page, so Case 8 and 9 rows start as REC_BIGONE. Case 8 drops all 10 columns (rows become home records), and Case 9 drops one (about 18 KB, still REC_BIGONE). These are the two shapes of finding F1 in the engine review.

## Verification

All runs used the native cubrid-testkit SQL runner (`cubrid-test-sql-run`), contained, in CS mode, with the same TC copy (sha256 `18e72130…` case, `5ee8ae29…` answer), configuration, testkit, CTP and JDK. Debug builds (`debug_gcc`) in the review worktree, built one after the other.

| Engine | Build id | Runner exit | `verify` exit | Verdict |
|---|---|---|---|---|
| Pre-fix `065c452fe8` | 11.4.7.2007-065c452 | 0 | 1 | **NOK**, total 1, success 0, fail 1 |
| Fixed `182431bea7` | 11.4.7.2012-182431b | 0 | 0 | **OK**, total 1, success 1, fail 0 |

Pre-fix differences (31 of 115 statement results, in Cases 1–6, 8 and 9; Case 7, the control, matches):

| Case | Pre-fix result |
|---|---|
| 1 | `sum(id)` 15150 (expected 20100), `sum(y)` 707 (1400), `count(distinct x)` 100 (1), 99 rows fail the value check, `p00`/`p01` 99/0 (49/50), `y = 7` finds 101 (200) |
| 2 | 100 older rows fail the value check, `y = 'dy'` finds 0 (100) |
| 3 | 200 of 300 older rows fail the value check, `x = 'dx'` finds 96 (300) |
| 4 | `remove partitioning` fails: `Error:-1121` (NOT NULL) |
| 5 | `reorganize` fails: `Error:-891` (no partition), then `Error:-493` on the partition counts |
| 6 | `sum(a)` 55 (300), `sum(n)` 17850 (18300), 49 rows fail the value check, `a = 5` finds 11 (60) |
| 8 | `sum(id)` 165 (210), `sum(y)` 88 (160), `p00`/`p01` 9/0 (4/5), the UPDATE and DELETE by `id` touch 0 rows (9, 1) |
| 9 | `remove partitioning` fails: `Error:-1121` |

No crash, assertion or core on either engine. `cub_server.err` was empty in both runs.

The previous delta review of #8690 also ran this TC at `d44208d08` on the fixed head and got PASS 1/1. Before this review, no run of the current TC on the pre-fix engine was recorded. The PR description's NOK result was for the older 7-case version.

## Coverage

See [coverage below](#coverage-table). Both changed paths were read in full and run on both engines.

### Coverage table

| Path / question | Owner | Evidence | Result |
|---|---|---|---|
| `cases/cbrd_28274.sql` content and NULL-safe checks | coordinator | full read | OK |
| `answers/cbrd_28274.answer` correctness | coordinator | hand arithmetic, fixed-engine run | OK |
| Fails before fix / passes after | verification worker; coordinator checked artifacts | testkit verdicts, answer diff | NOK / OK |
| `_26_2h` folder fit for release/11.4 | coordinator | `git ls-tree`, `git log` on release/11.4 | OK |
| Parity with develop #4371 | coordinator | byte `diff` | identical |
| Merge with current release/11.4 | coordinator | `git merge-tree` | clean |

Not applicable: concurrency, storage, recovery and HA reviews of engine code. The engine change was reviewed separately in [pr-8690-review.md](pr-8690-review.md) and [pr-8690-delta-review.md](pr-8690-delta-review.md).

## Limits

- Debug build only. A release build was not run. The TC is deterministic SQL, so the build type is not expected to change its result.
- The pre-fix run was done once. It took 15.8 s against 2.8 s on the fixed engine. This was not investigated, because the verdict comes from the result diff, not the time.
- As the engine delta review noted, REC_RELOCATION source rows and LOB columns are not covered by this TC. That is optional extra coverage, not a defect.
- The coordinator did not rerun the testkit. It checked the worker's verdict files, exit codes, TC hashes, build ids and the full answer diff.

## Budget

Bounded mode, no hard cap enforced. 1 verification worker (Sonnet): about 146k tokens, 59 tool calls, 19.5 min. The coordinator (Opus) handled TC reading, arithmetic, branch checks, the report and publication. Per-agent account usage was not measured.
