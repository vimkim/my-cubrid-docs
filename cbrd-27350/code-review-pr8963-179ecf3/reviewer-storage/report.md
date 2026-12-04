<!-- Reviewer R2 (storage + output consumers), Claude Code subagent, model sonnet. Returned as final text; saved verbatim by the coordinator. -->

# Review report for PR #8963 (Storage and output-consumer role)

## 1. Pinned identity
- HEAD is `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`, and the merge-base with the pinned base is `a76b0c0f689b3148eb70d63901817872bfbdd3ce`.
- `gh-pr-info` reports PR #8963, OPEN, `headRefName=CBRD-27350`, `baseRefName=develop`.
- Diff: 5 files (`util_cs.c`, `file_manager.c`, `storage_common.h`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/test_oos_spacedb.cpp`).
- Testcase repos:

| Repo | Fetched `origin/develop` | `origin/tc/pr-8963` |
|---|---|---|
| private-ex | `c639862082` | `fc37d6c55` (3 commits; 5 files changed: 4 answers, 1 new TC) |
| cubrid-testcases | `8cb80a6046` | `df5252a03` (init commit only; no changes) |
| cubrid-testcases-private | `b34c97215c` | none |

## 2. Inspected paths
- **Engine:**
  - `src/storage/file_manager.c`: `file_spacedb` (8084-8115), `file_tracker_item_spacedb` and `file_tracker_spacedb` (12505-12625), `file_tracker_map` (10588), `file_create` (3822-3840).
  - `src/storage/file_manager.h`: the `FILE_TYPE` enum.
  - `src/storage/oos_file.cpp`: `oos_create_file_internal` (1143-1160).
  - `src/storage/heap_file.c`: 14710-14745 (OOS target), 14972-15000 (demotion), 15040-15100 (OOS file creation).
  - `src/object/object_representation.c`: 6140-6320 (spacedb pack and unpack).
  - `src/communication/network_interface_cl.c`: `netcl_spacedb` (11500-11567, SA and CS branches).
  - `src/communication/network_interface_sr.cpp`: `netsr_spacedb`.
  - `src/executables/util_cs.c`: `spacedb()` (977-1260) and `spacedb_get_size_str` (3965).
  - `msg/en_US.utf8/utils.msg`: spacedb messages, set 19.
- **Testcases:** the spacedb scripts and answers in private-ex (`shell`, `shell_heavy`, `shell_perf`, `medium`) and cubrid-testcases (`sql`, `medium`), plus the `tc/pr-8963` branch contents.

## 3. Invariants checked and safety facts

**Invariant A: only FILE_OOS files feed the OOS row, and every FILE_OOS file does.**
- `file_tracker_item_spacedb` switches on `fhead->type`:
  - BTREE and BTREE_OVERFLOW_KEY map to INDEX.
  - FILE_OOS maps to OOS (the changed line, `file_manager.c:12551-12554`).
  - HEAP, HEAP_REUSE_SLOTS and MULTIPAGE_OBJECT_HEAP map to HEAP.
  - Everything else maps to SYSTEM.
- Only `oos_file.cpp:3157` (`file_alloc` on the OOS vfid) allocates `PAGE_OOS` pages. No other file type holds OOS chunks. Evidence level 2.
- The heap overflow file holds heap records that are too large for a page. After demotion the inline record is bounded by `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` (`heap_file.c:16115`), so it holds no OOS data. This is source-only, level 2.

**Invariant B: FILE_OOS is always permanent, so it never reaches the temp counter.**
- `oos_create_file_internal` calls `file_create(FILE_OOS, ..., is_temp=false, is_numerable=false)` at `oos_file.cpp:1156-1157`.
- Its only production caller is `heap_file.c:15090`.
- `file_create` registers every `!is_temp && type != FILE_TRACKER` file in the tracker (`file_manager.c:3822-3830`). `file_Tempcache.spacedb_temp` is only incremented when `is_temp` (3833-3839).
- `FILE_TYPE_IS_NEVER_TEMP(FILE_OOS)` is true (`file_manager.c:167-171`).
- OOS pages are therefore counted only through `file_tracker_map`. Level 3.

**Invariant C: the "-" row still sums every row.**
- The loop `for (i = 0; i < SPACEDB_TOTAL_FILE; i++)` (`file_manager.c:8108`) now runs over 5 entries: INDEX, HEAP, OOS, SYSTEM, TEMP. OOS is index 2, and TOTAL is index 5 after TEMP.
- The tracker file itself is added to SYSTEM (12608-12611), which is unchanged.
- Level 3, plus the PR's own unit test.

**Invariant D: the SA path and the CS path agree.**
- Both call `file_spacedb` with `SPACEDB_FILE_COUNT` entries (SA at `network_interface_cl.c:11541-11555`, CS via `netsr_spacedb`).
- Pack, unpack and size all loop to `SPACEDB_FILE_COUNT`. The total is packed as a 6th entry (6168, 6213, 6294).
- `util_cs.c` prints `file_type_strings[i]` for `i < SPACEDB_FILE_COUNT`. The new `static_assert` ties the label count to the enum.
- Level 3.

**Invariant E: the new row label fits the message format.**
- The format `%1$-10s %2$5d ...` (utils.msg line 43) takes the label as an argument, so no catalog change is needed for any locale.
- "OOS" fits the 10-character field.
- I emulated the format string in bash. The OOS and INDEX lines of the TC branch's `test4.answer` are byte-identical to the emulated output (evidence: scratchpad `emu.txt` versus `got.txt`, `IDENTICAL`). Level 4 for the format only.

**Unproven:** nothing was executed here, because the build was off limits. The `-C` versus `-S` agreement and the 6-entry pack and unpack were not run against a live server.

## 4. Candidate findings

### C1 (P1): `cbrd_20644.sh` fails in the default size unit once the OOS row exists
- **Source-only; not executed.**
- **Location:** `shell/_06_issues/_17_1h/cbrd_20644/cases/cbrd_20644.sh`, lines 58-69 and 113-131; data from `insert.sql`. The TC branch left it unchanged.
- **Data goes to OOS (level 3).**
  - The table is `t1(c1 int, c2 varchar(8000))`. It gets about 262,143 rows of `rpad('a', 8000, ' ')` with `enable_string_compression=no`.
  - The auto inline target is `(page_capacity - 4*SPAGE_SLOT_SIZE) / 4` aligned down (`heap_file.c:14729-14744`). The capacity is `spage_max_record_size - sizeof(HEAP_CHAIN)`, which is about 16.27K for a 16K page, so the target is about 4.06 KB.
  - `oos_trigger_threshold` defaults to 0 (`system_parameter.c:5848-5853`), so the target is automatic.
  - A row of about 8 KB exceeds the target, and the 8000-byte column is larger than the 24-byte stub. It is demoted (`heap_file.c:14972-15033`).
  - So `t1` creates one OOS file with a very large number of user pages, about 131K to 262K pages depending on chunk packing.
- **Parse logic.**
  - Line 43 slices the files section of the output into `file.txt`.
  - Lines 44-46 delete lines containing "description" or "type" and blank lines.
  - Lines 59-60 move the `TEMP` row to `file2.txt`. The remaining rows are INDEX, HEAP, **OOS**, SYSTEM and "-".
  - Line 63 strips `[A-Za-z_-]`, which removes the labels and the "M" unit.
  - Line 68 applies awk `{for each field: if ($i>0) ok else nok}` to every remaining row, so every column of the new OOS row must be strictly greater than 0.
- **Why it breaks the default-unit runs (s1, s2, s5, s6).**
  - Human-readable output is `"%9.1f M"` with at least MB scaling (`util_cs.c:3982-3993`). With a 16K page, 1 page is 0.0156 M and 3 pages is 0.0469 M, both of which print `0.0`. 4 pages prints `0.1`. awk treats `0.0` as the number 0, so `0.0 > 0` is false and the check records `nok`.
  - `file_table_pages` for the OOS row is `fhead->n_page_ftab`. This counts the header page: in the TC branch's `test4.answer`, INDEX has 39 files and 39 ftab pages.
  - For a non-numerable permanent file, the header page holds about half a page of partial entries and half a page of full-sector VSID entries, roughly 1000 entries (`file_manager.c:3601-3615`). Further table pages hold about 2040 entries each.
  - At 131K pages there are about 2048 sectors, so `n_page_ftab` is about 2. At 262K pages there are about 4096 sectors, which gives 3, or 4 if the partial table overflows into a second page. In the likely case this prints `0.0 M`. In the worst case it prints `0.1 M`.
  - Other columns: `file_count` is 1 (passes), `used` is huge (passes), `reserved` is the free pages left after sector expansions, which can print `0.0` but only rarely.
- **Before and after.** Previously OOS pages were folded into HEAP, whose ftab count also includes dozens of system heap files, so every column was well above 0.1 M. A single OOS file cannot reach that.
- **PAGE-unit runs (s3 and s4) should pass.** All OOS columns are raw positive integers, so the only failure risk is a reserved count of exactly 0 (a very small probability).
- **Verdict: likely breaks** (4 of 6 `analyze_result` calls: s1, s2, s5, s6). Evidence level 3 for the data going to OOS and for `ftab` being at most about 3 pages; the exact printed value is unverified. Coordinator replay is not done.
- **Cheapest decisive check:** run this one TC (about 1 h) with `cubrid-test-shell-run` on a build of PR head 179ecf35a1, then `cat s1.log` (and `file.txt` if kept) and read the OOS row. Faster alternative: after the insert, run `cubrid spacedb -p -S` once and read the OOS row.
- **Fix direction (TC side):** in `analyze_result`, exclude the OOS row from the "all > 0" loop (for example `sed -i '/OOS/d'` on `file.txt` after capturing it to its own file). Then assert only `file_count >= 1` and `used > 0` for it. Alternatively, run the OOS check in PAGE unit only.

### C2 (P3, unproven): the wire format grows with no version gate
- `SPACEDB_FILE_COUNT` goes from 5 to 6, so the packed `files[]` reply grows from 80 to 96 bytes. `or_unpack_spacedb` does not check the buffer length.
- A new `cubrid spacedb -p` client talking to an older server (CS mode) would read 16 bytes past the reply. The only guard is a debug-build `assert` in `netcl_spacedb`.
- Source-only, level 2. The old comment in `file_manager.c` said "keep the spacedb wire/output format stable". The network handshake release-compatibility check (not inspected here) probably covers this case. This is for the coordinator and Recovery/HA to decide, not an assigned defect.

## 5. Per-testcase results (every `spacedb` call with `-p`)

The detailed files section prints only when `-p` is given: `filesp` is set only if `purpose` is true (`util_cs.c` near line 1097). Every call without `-p` is unaffected.

| TC (private-ex `origin/develop`) | Parse logic and evidence | Verdict |
|---|---|---|
| `shell/_29_features_920/issue_11161_volume` (`test4`, `test5`, and the two `_windows` answers) | Exact `compare_result_between_files`, so the new row changes the text. Line 76 uses `awk '/INDEX/'`, which is not positional. | **Breaks on base. Fixed by the TC branch:** each of the 4 answers gains `OOS 0 0 0 0 0` between HEAP and SYSTEM, whitespace-exact, and the "-" row is unchanged. The `char(500)` rows are about 520 bytes, below the roughly 4060-byte target, so OOS really is 0 files. Safe after the branch. |
| `shell/_06_issues/_17_1h/cbrd_20644` | See C1 | **Likely breaks. Unchanged on the TC branch. Needs an update.** |
| `shell/_06_issues/_24_1h/cbrd_25180:65` | `grep -w "TEMP" test.txt \| awk '{print $2}'`. "TEMPORARY" does not match `-w TEMP`, and OOS does not match. | Safe (level 3) |
| `shell/_40_guava/cbrd_26678:102` | `awk '$1=="HEAP"{print $3; exit}'` in PAGE unit, as a before/after difference. The tables are `tb` (about 170 bytes per row) and `sm`, which never reach OOS, so HEAP deltas are unchanged. | Safe (level 3) |
| `bts_15260:23` and `bts_15930:18` | `grep "INDEX" spacedb.log \| awk '{print $3}'`. Only the INDEX row contains "INDEX". | Safe (level 3) |
| `_40_guava/cbrd_27071_crash`, `cbrd_27071_shapes`, `cbrd_28021_shard_put` | `awk '$1=="INDEX"{print $2; exit}'`, a label match. | Safe |
| `_06_issues/_13_1h/bug_bts_10863:49` | `spacedb -p -S` runs with no output check. | Safe |
| `shell_heavy/.../bug_bts_16672_1:34-40` | `tail -n 2 \| grep '-' \| awk '{print $3/$5}'`. This anchors on the end of the file: the "-" row and the trailing blank line. The OOS row has no hyphen. | Safe |
| `_32_features_930/.../_03_multiple_volume:13-15` | `grep -i 'index_v1'` matches volume rows only. | Safe |
| `shell_perf/.../cbrd_27236_temp_reserve:88` | `awk '$1=="TEMPORARY" && $2=="TEMPORARY"'`. This reads the volumes section, not the files section. | Safe |
| All `spacedb` calls without `-p` (about 70 scripts) | The files section is not printed. | Safe |

- **`medium/` in private-ex:** the grep found no spacedb hits.
- **cubrid-testcases (`sql/`, `medium/`):** one hit, a comment in `sql/_36_guava/cbrd_26678/cases/cbrd_26678.sql:50`. No consumer.
- **cubrid-testcases-private (`origin/develop`):** top-level directories are `HA`, `interface`, `longcase`, `manually`, `random_query_generator`, `shell_ext`. There is no `shell/` or `medium/`. The `git grep` over the whole tree and over those five directories timed out at 110 s and 120 s, so this repo is **not covered**.
- **Files-section keyword search:** `file_table_pages`, `file_table_size`, "Detailed space description" and `data_type +file_count` appear only in `cbrd_20644.sh`, `cbrd_25180.sh` and the four `issue_11161_volume` answers, across private-ex and cubrid-testcases.
- **`bug_bts_11676` answers and `bug_bts_15912/cubrid.answer`:** these mention only the utility name or usage, not the row list. Safe.

**TC branch `tc/pr-8963`:**
- The new `shell/_40_guava/cbrd_27350/cbrd_27350.sh` reads the output by label and field count, not by row position.
- It was not executed here, and I did not audit its checks beyond skimming.
- Check 2 asserts a fresh DB has `OOS 0 0 0 0 0`. That holds only while no system class row exceeds the automatic target.

## 6. Cleared risks
- No FILE_TYPE other than FILE_OOS can hold OOS pages, and FILE_OOS cannot be temporary (Invariants A and B, level 2-3).
- Total-row arithmetic and SA versus CS agreement are consistent at source level.
- No consumer of the new row is positional except `cbrd_20644` (all-values-positive loop) and the exact-text answers (`issue_11161_volume`).
- Human-readable unit rounding for the HEAP row is not a concern, because HEAP still contains the many system heap files.

## 7. Rejected hypotheses
- **`cbrd_26678` HEAP delta shrinks because OOS pages left HEAP.** Rejected: neither `tb` nor `sm` rows exceed the OOS target.
- **`cbrd_25180` mismatches an "OOS" or "TEMPORARY" line.** Rejected: `grep -w` word boundary.
- **Localized message catalogs need a new row label.** Rejected: the label is a `%s` argument.

## 8. Unresolved questions
1. **`cbrd_20644` verdict:** needs one local run (see C1).
2. **Does `cbrd_20644` run in gha-ci?** Check retained history with `cubrid-tcc` for the PR run. If yes, the failure should show up.
3. **`cubrid-testcases-private` spacedb consumers:** `git -C /home/vimkim/gh/cubrid-testcases-private/develop grep -l -i spacedb origin/develop -- <one dir>` per directory in the background. Alternatively use a `git clone` with a checkout and `rg`.
4. **Documentation:** I did not check `/home/vimkim/gh/cubrid-manual` for a `spacedb -p` output example that would need an OOS row.
5. **Mixed-version wire compatibility (C2).**

## 9. Coverage and budget
- **Coverage: partial.** Assignment 1 is complete at source level. Assignment 2 is complete for private-ex and cubrid-testcases, and blocked (timeout) for cubrid-testcases-private.
- **Budget:** about 48 tool calls, slightly over the ~45 target, because the private-repo greps timed out. No source or testcase files were modified, and nothing was built, started or pushed. A stray background `git grep` that I started on the private repo was killed.
- **Evidence labels:** all findings are source-only except the whitespace emulation of the answer lines (level 4 for the format only).

## Addendum (R2, after the first report): cubrid-testcases-private is now covered

The earlier timeouts were a cold git cache. The full `git grep` of `origin/develop` (`b34c97215c`) ran in 0.7 s with exit 0. The only `spacedb -p` caller is `longcase/shell/_30_banana_qa/issue_9576/cases/issue_9576.sh:30` (`cubrid spacedb $db -s -p`). Its output goes to stdout and is never parsed or compared, and the directory has no answer file; the verdict comes from `LOCK` greps (lines 107-131). Verdict: safe (level 3). The other `spacedb` callers there (`longcase/shell/1hour/bug_bts_15419_*`, `bug_bts_5528`, `bug_bts_8163`, `3hour/bug_bts_16219`, `5hour/bug_bts_16581`, `5hour/bug_bts_6396`, `_06_issues/_14_2h/bug_bts_13992`, `shell_ext/HA/bug_bts_11994`, `shell_ext/general/bug_bts_15066` and `bug_bts_15084`) do not pass `-p`. The files-section keyword search found no hits. Coverage is now complete for all three testcase repositories.
