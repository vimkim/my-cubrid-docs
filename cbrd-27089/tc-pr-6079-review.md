# Private TC PR #6079 Code Review (`CBRD-27089`)

- **PR:** [CUBRID/cubrid-testcases-private-ex#6079](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/6079) (`[CBRD-27089] Add testcase for the OOS chains of a partitioned table owned by its partitions`)
- **Author:** `sjkimxxx`
- **Issue:** [CBRD-27089](https://jira.cubrid.org/browse/CBRD-27089) (fixed in [CUBRID/cubrid#7927](https://github.com/CUBRID/cubrid/pull/7927))
- **Reviewed Snapshot:**
  - Base / Merge-base: `develop` @ `d0b63a8062bb3caf5c5110df1860d3f5ec375a59`
  - Head: `cbrd_27089` @ `60bded5a3c8509f053c0881c802e4981bf2195c1`
  - Changed files (2 added, +750 / -0):
    - `shell/_40_guava/cbrd_27089/cases/cbrd_27089.sh` (+550)
    - `shell/_40_guava/cbrd_27089/cases/cbrd_27089.answer` (+200)
- **Review Date:** `2026-12-29` (`Asia/Seoul`)

## Verdict and Follow-up

- **Verdict:** `no-confirmed-findings`
- **Confirmed Blocking Defects:** `0` (`P0: 0`, `P1: 0`, `P2: 0`)
- **Non-blocking Minor Notes:** `3` (`P3`)
- **Follow-up Review Required:** `no`

The shell testcase passes all 51 assertions (`cbrd_27089-1` through `cbrd_27089-51 : OK`, 0 `NOK`, 66 s runtime) in a live contained `cubrid-testkit` `shell` execution against a clean `develop` `debug_gcc` build (`CUBRID/cubrid` @ `6626f31b3b8274c32683bea81dfa16171020b65b`), satisfies the `shell/` rulebook (`cubrid-tc-rules-check` `PASS`), and has all 35 answer-file MD5 digests independently verified.

## Confirmed Findings

None.

## Non-blocking Minor Notes (`P3`)

1. **[P3] Follow-up commit prefix (`Revise testcase for ...`):** Commits `dd5a8df4` and `60bded5a` start with `Revise testcase for ...` rather than keeping `Add testcase for ...` for changes to a new TC within the same PR. Non-blocking because `cubrid-tc-rules-check` passes and the PR title (`[CBRD-27089] Add testcase for ...`) supplies the squash-merge commit title on `develop`.
2. **[P3] `S8` (`s8_move`) value overwrite before `End` comparison:** At `shell/_40_guava/cbrd_27089/cases/cbrd_27089.sh` lines 375–381, `INSERT ... ON DUPLICATE KEY UPDATE id = 15` moves row `1` (`X'84'*100`) to `p1`, and the subsequent `REPLACE INTO s8_move PARTITION (p1)` overwrites it with `X'8C'*100` before `values.log` reads `md5(v)`. Reading `s8_move` immediately after the `ON DUPLICATE KEY UPDATE` move would verify the moved payload directly, though value preservation on non-reassigned moves is already verified in `s7_keep`.
3. **[P3] `S12` (`s12_hash`) zero-row partition assumption in `hash_owners`:** At line 490, `hash_owners` expects `0/0` (`Has_oos_file=0, Oos_num_recs=0`) for any partition with `0` rows. After `ALTER TABLE s12_hash ADD PARTITION PARTITIONS 2`, this relies on pre-existing `p0` and `p1` (which already created OOS files before data redistribution) each retaining at least one of the 6 rows (`id = 1..6`), which holds deterministically on current `develop`.

## Testcase Review Checklist

| Check | Assessment | Evidence |
|---|---|---|
| Placement (`_40_guava`) | Pass | `CBRD-27089` is a `Sub-task` with `Planned Version: guava` (Resolved Fixed in `guava`); `shell/_40_guava/cbrd_27089/cases/cbrd_27089.sh` matches `shell/rules/writing-rules.md`. |
| Shell vs SQL justification | Pass | Reads volatile volume/file/page IDs from `SHOW ALL HEAP OOS`, waits for vacuum reclamation, and exercises `loaddb -C/-S`, `csql -S`, and `checkdb -S`. |
| Scenario & bug-path coverage | Pass | Covers S1–S15 and End: `FORCE_OUTLINE` (>24 B stored size boundary), multi-chunk 40 KB / 20 KB `BIT VARYING`, `RANGE`/`LIST`/`HASH`, `FORCE_OUTLINE` partition key, `INSERT ... SELECT`, `MERGE`, out-of-range partition error + positive control, `UPDATE` move/stay/rollback, `REPLACE` & `ON DUPLICATE KEY UPDATE`, `DELETE` + vacuum reclaim (`vacuum_pass` + `wait_until 60`), `PROMOTE PARTITION` + root `DROP`, `loaddb -C`, partition DDL (`PARTITION BY`, `REMOVE PARTITIONING`, `ADD PARTITION`, `REORGANIZE PARTITION`), client-flushed `UPDATE`/`INSERT` via row triggers, `ALTER ... MODIFY`, standalone `csql -S` + `loaddb -S`, MD5 value comparison (`cbrd_27089.answer`), and `checkdb -S` including `-1438` `was skipped` log verification (`${db}_checkdb.err`). |
| Answer file integrity | Pass | Independent Python check verified all 35/35 MD5 digests across 21 tables in `cbrd_27089.answer` match the inserted values. |
| Script hygiene & isolation | Pass | Quoted heredocs (`<<'EOF'`), proper `abort` path (`write_nok`, `do_cleanup`, `finish`, `exit 1`), normal completion without `exit`, `cubrid deletedb` wrapper cleanup, 20M DB/log volumes, no `/tmp`, no `pkill`, no fixed `sleep`. |

## Engine Cross-Checks

Verified against `CUBRID/cubrid` (`develop` @ `1a438515fc1c2e40671256cb79288aa5cd263b5b` / `6626f31b3b8274c32683bea81dfa16171020b65b`):
- `FORCE_OUTLINE` inline stub size gate (`col_size > OR_OOS_INLINE_SIZE` in `src/storage/heap_file.c:16328-16337`).
- `SHOW ALL HEAP OOS` partition enumeration (`heap_get_class_partitions` in `src/storage/heap_file.c:28986-29017`).
- `checkdb` skip notification (`ER_HEAP_OOS_CHECK_UNREFERENCED_SKIPPED` = `-1438`, `"was skipped"` in `msg/en_US.utf8/cubrid.msg:1583`).

## Verification Results

1. **Rulebook check:** `cubrid-tc-rules-check --repo . --branch CBRD-27089 --base origin/develop --json` -> `PASS` (`error: 0`, `warning: 0`, rulebook synced).
2. **Shell syntax:** `bash -n shell/_40_guava/cbrd_27089/cases/cbrd_27089.sh` -> exit `0`.
3. **Answer MD5 verification:** Python digest verification across all 35 answer rows -> `35/35 matched`.
4. **Live native testkit `shell` execution (debug build):**
   - Engine build: `CUBRID/cubrid` @ `6626f31b3b8274c32683bea81dfa16171020b65b` (`debug_gcc`, clean `develop` ancestor).
   - Configuration: `TESTKIT_NATIVE=shell`, `TESTKIT_CONTAIN=1`, `scenario_disk=on`, `parallel_slots=1`, `testcase_retry_num=0`.
   - Result: `RUNNER_EXIT=0`, `testkit-focused.py verify --suite shell` exited `0` (`total=1`, `success=1`, `fail=0`, `66 s` case duration), all 51 verdicts `cbrd_27089-1 : OK` through `cbrd_27089-51 : OK`, `0` `NOK`.
5. **Scope limits:** Local verification ran on `debug_gcc` (`6626f31b3b`) only; release build and pre-fix engine build (`1a8c705`) failure reproduction reported in the PR description were not re-run locally.
