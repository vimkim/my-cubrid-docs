# Code review: CUBRID/cubrid#9461 (CBRD-29211)

Goal: decide whether clearing the unwritten bytes of a heap record is safe to merge, and whether it fixes the serial log records whose length changes from run to run.

**Result: the change is correct and it fixes the problem. No blocking defect was found.** Three P3 notes remain: one about the new test, one about the PR text, and one about an older problem outside this PR.

## Verdict and follow-up

| Item | Value |
|---|---|
| Verdict | `no-confirmed-findings` (nothing blocking) |
| Confirmed findings | P0: 0, P1: 0, P2: 0, P3: 3 (one of them existed before this PR) |
| Follow-up review required | No. No material risk is open. |
| Decision required | No |
| Head | `51895fa33f775a6afd90a8bb3065075467810554` |
| Base and merge base | `5d86d4e3a3b9eae79ed458eca6377064eff3c9bb` |
| Comparison | `git diff 5d86d4e3a3b9eae79ed458eca6377064eff3c9bb 51895fa33f775a6afd90a8bb3065075467810554` |
| Patch SHA-256 | `7f6aefccdd4bbd79fccf4f6f36a69f35b9e063a583f948ced385644dc250d971` |
| Testcase PRs | [cubrid-testcases#5365](https://github.com/CUBRID/cubrid-testcases/pull/5365) and [cubrid-testcases-private-ex#6125](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6125), both without changes |
| Review date | 2026-12-30 (KST) |

**About the seven rounds.** This is attempt 7, but there is no disagreement to settle. All attempts used the same head. The PR has no earlier review report, comment or verdict, and `cubrid-pr-flow` counts 0 consecutive blocking attempts. The earlier attempts ended without a result.

## What the change does

`heap_attrinfo_transform_columns_to_disk ()` builds a record in a buffer that nobody clears. It now fills three areas with zeros before it writes the columns: the variable offset table, the fixed columns, and the bound bits (the bits that mark NULL). If these areas do not fit in the buffer, it returns `S_DOESNT_FIT` first, and the caller retries with a larger buffer.

## Findings (all P3, not blocking)

### T-1: the "long comment" test repeats the plain serial test

- **Location:** [`test_oos_sql_record_padding.cpp:266`](https://github.com/CUBRID/cubrid/blob/51895fa33f775a6afd90a8bb3065075467810554/unit_tests/oos/sql/test_oos_sql_record_padding.cpp#L266), `CommentedSerialWriteChangesOnlyTheChn`.
- **Problem:** the comment in the code says that a long comment "moves the columns behind it". It does not.
  - The comment is 1,000 copies of `x`, which CUBRID compresses. `disk_size (comment)` is 24.
  - `comment` is the last variable column of `_db_serial`, so no variable column follows it.
- **Measured:** the stored row is 240 bytes, against 216 for the plain serial. Both use 2-byte offsets, so both tests check the same layout.
- **Impact:** the test is correct but adds almost no coverage. The shell testcase `cbrd_28802.sh` does cover a long row, because its comment does not compress.
- **Suggested fix:** use text that does not compress and correct the code comment, or remove the test.

### DOC-1: the PR text says "always 0", but client-built rows can still hold leftover bytes

- **Location:** PR body, Purpose and Remarks. The code is [`put_varinfo ()`, `transform_cl.c:649`](https://github.com/CUBRID/cubrid/blob/51895fa33f775a6afd90a8bb3065075467810554/src/object/transform_cl.c#L649), which this PR does not change.
- **Problem:** `CREATE SERIAL` stores a row that the client builds. In a release build, the client moves past the padding of the offset table without writing it. The Remarks name only rows written by an earlier build as the source of a longer first write.
- **Measured:** in a release build of the PR head, the first `NEXT VALUE` after `CREATE SERIAL` logged 24 bytes for one of two serials. The other 1,279 of 1,280 records were 16 bytes.
- **Impact:** at most one longer record after a client write. Recovery is not affected. `cbrd_28802.sh` draws one value before it measures, so it is not affected either.
- **Suggested fix:** say in the PR text that the guarantee covers rows built by the server, and that the first write after `CREATE SERIAL` or `ALTER SERIAL` can still be longer.

### JSON-1 (existed before this PR): JSON strings keep leftover bytes in release builds

- **Location:** [`or_put_string_aligned_with_length ()`, `object_representation.h:2459`](https://github.com/CUBRID/cubrid/blob/51895fa33f775a6afd90a8bb3065075467810554/src/base/object_representation.h#L2459).
- **Problem:** after each string it moves past up to 3 padding bytes without writing them. Debug builds fill them with zeros, which hides this.
- **Measured:** we added a JSON column case to the PR's test and ran it on a release build of the head. The two records differed at bytes 35, 49, 50 and 51.
- **Impact:** no wrong result, because readers skip these bytes. Old buffer contents can reach the volume. Serial rows have no JSON column.
- **Suggested fix:** handle it in a separate issue, for example with `or_put_align32 ()`.

## Does the fix work?

| Check | Without the fix | With the fix |
|---|---|---|
| `test_oos_sql_record_padding`, debug | 3 of 3 cases fail (serial row bytes 68-71) | 3 of 3 pass |
| `test_oos_sql_record_padding`, release | 3 of 3 cases fail (serial row bytes 30-31 and 68-71) | 3 of 3 pass |
| Partial redo lengths, release, 1,280 serial writes through `csql -S` | 1,276 of 16 bytes, 2 of 24, 2 of 32 | 1,279 of 16 bytes, 1 of 24 (see DOC-1) |
| Partial redo lengths, debug, 3,200 serial writes | not run | all 16 bytes |
| `cbrd_28802.sh` in CI on this head | - | passed in 6 of 6 runs, 2026-12-23 to 2026-12-27 |

"Without the fix" is the PR head with only the `heap_file.c` change reverted.

## Safety facts

Evidence levels: 3 is a complete source argument, 4 an executed probe, 5 a reproduction in the running database.

| Fact that makes the change safe | Evidence | Level |
|---|---|---|
| The new clearing never destroys a value that is still needed. | Both reviewers checked every caller independently: the output buffer is always separate from the old row, the values, and the out-of-row (OOS) data. A retry rebuilds the whole record. | 3 |
| The cleared range starts after the header and ends where the first variable value begins. | [`heap_file.c:18233-18239`](https://github.com/CUBRID/cubrid/blob/51895fa33f775a6afd90a8bb3065075467810554/src/storage/heap_file.c#L18233-L18239); the unit tests cover 1-byte and 2-byte offsets | 3, 4 |
| The early return adds no retry. | Every case it rejects was already rejected by the check at `heap_file.c:18287`. It runs before any `INCR` or `DECR` is applied. | 3 |
| Recovery works for rows that an earlier build wrote. | A release build without the fix wrote a serial row, then a build with the fix wrote it again and was killed with `kill -9`. In 20 rounds, 18 kills hit after new values were committed. No value was lost in any round, and `checkdb` passed. We did not check each old row for leftover bytes. | 5 |
| Nothing else reads these bytes. | A search for whole-record comparisons found one runtime use, the undo of a serial DDL, where a difference only skips a shortcut. | 3 |
| A master and a replica can run different builds. | The record format and length do not change, and a replicated serial write logs the whole row. | 3 |

Concurrency does not apply: the change touches only a private buffer and adds no latch, lock or shared state.

## Cost

The PR says the cost was not measured, so we measured it: release builds, `csql -S`, three runs each, user-mode instructions.

| Workload | Without the fix | With the fix |
|---|---|---|
| Insert 100,000 rows of `(int, varchar)` | 2,686-2,812 million | 2,690-2,804 million |
| Insert 20,000 rows of 400 `INT` columns | 15,746-15,751 million | 15,741-15,745 million |

The difference is within the variation between runs. The host was shared, so this supports "no visible cost" and not an exact figure.

**Older behavior worth its own issue:** when the fixed columns do not add up to a multiple of 4 bytes, for example with one `SMALLINT`, the server builds every row twice. The first attempt is always too small. We counted 8 build passes for 4 records. This PR does not cause it, but the clearing also runs twice for such tables.

## Testcases

- `cubrid-tc-rules-check --pr 9461 --base origin/develop --fetch` passed for both repositories: 0 errors, 0 warnings, 0 testcase files.

```text
cubrid-tc-rules-check origin/tc/pr-9461 (86afcc0915) vs origin/develop (merge-base bebd9d6213)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
cubrid-tc-rules-check origin/tc/pr-9461 (df2d8febe2) vs origin/develop (merge-base 4fc0e32a8e)
PASS: 0 error(s), 0 warning(s), 0 waived, 0 TC file(s) checked, 0 skipped
```

- **The empty testcase PRs are justified.** SQL output does not change, and `cbrd_28802.sh` already checks that the lengths are equal. With no changed testcase, the rulebook checks for labels, placement and answers have nothing to judge.
- **Limit:** `cbrd_28802.sh` failed only now and then before the fix, so it is a weak guard. The new unit test fails every time without the fix, but the `gha-ci` suites do not run unit tests.
- **Optional:** the description of `cbrd_28802.sh` says that a first write in a release build was 32 bytes for `z0` and 24 for `z1k`. That is now history. The workaround it explains is still needed because of DOC-1.

## Static analysis

`cubrid-static-check` exited with 0 and analyzed the one changed file under `src/`.

| Check | New findings |
|---|---|
| cppcheck | 0 |
| clang-tidy (bugprone) | 0 |
| Duplicated code | 0 |
| Function complexity | 0 flagged; `heap_attrinfo_transform_columns_to_disk` went from 12 to 13 |

## Checks run and limits

- **Unit tests, head, debug:** 40 of 40 passed. These are the OOS tests for SQL, delete, update, record flags and server crash, with their fixtures.
- **Unit tests, head, release:** the PR's three cases, `test_oos_sql_serial` and `test_oos_sql_serial_keep_form` passed. The only failure was the JSON case that we added for JSON-1.
- **Not run:** the other unit tests, and `cbrd_28802.sh` on this host. The CI results above cover the latter.
- **Local release build:** we turned off `-Werror` for GCC 11.5. The CI release build passed.
- **CI:** the latest run (52126753545) has 3 failed shell testcases: `_enhance_b2.sh`, `cbrd_27494.sh` and `cbrd_29180.sh`. `cubrid-tc-health` lists all three as flaky and none as likely new. We did not analyze them further.
- **Newer develop:** the branch merges with develop `674d6b0b42` without a text conflict. This review covers only the base above.
- **Not covered by a test:** 4-byte offsets, tables without variable columns, and the new early return. Reading the code showed no problem there.

## Coverage and budget

| Path | Reviewer | Result |
|---|---|---|
| `src/storage/heap_file.c` and its callers | Engine (Opus): systems, concurrency, storage | Complete |
| Serial log, recovery, replication, other record builders | Recovery and tests (Sonnet) | Complete |
| `unit_tests/oos/sql/` (test and `CMakeLists.txt`) | Recovery and tests (Sonnet) | Complete |
| Both testcase PRs, static analysis, builds, probes | Coordinator | Complete |

Two reviewers were enough for 8 changed engine lines. The shared question, whether the clearing can destroy a live value, went to both; both answered no.

One reviewer claim was corrected: T-1 first said that the serial rows use 1-byte offsets, and the measurement shows 2-byte offsets.

The budget was bounded, with no enforced cap. The target was about 40 tool calls for each reviewer. The engine reviewer used 40 (261,000 tokens) and the recovery reviewer 56 (236,000 tokens). Coordinator usage was not measured.
