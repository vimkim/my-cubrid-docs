<!-- Reviewer R1 (systems + compatibility), Claude Code subagent, model opus. Returned as final text; saved verbatim by the coordinator. -->

I found no defects in PR #8963. The C/C++ changes are correct in every build that compiles them. Every consumer of the enum order, the category count or the `spacedb -p` row layout is either safe or only takes in-tree `spacedb` replies, from released versions that have no OOS. One risk sits in the testcases repo, not the engine: one shell testcase may now fail. I did not run it.

## Pinned identity
- `git rev-parse HEAD` gives `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`, and the merge base is `a76b0c0f689b3148eb70d63901817872bfbdd3ce`, as assigned. The working tree is clean.
- The diff touches 5 files (+255/−5): `src/executables/util_cs.c`, `src/storage/file_manager.c`, `src/storage/storage_common.h`, `unit_tests/oos/CMakeLists.txt` and the new `unit_tests/oos/test_oos_spacedb.cpp`.

## Paths inspected
- **Engine:** `storage_common.h:593-603`, `file_manager.c` (`file_spacedb` 8087-8115, `file_tracker_item_spacedb` 12521-12572, `file_tracker_spacedb` 12583-12615, `file_create` temp/tracker branch 3820-3838, temp destroy 4269-4272), `object_representation.c:6143-6305`, `network_interface_cl.c:11500-11570`, `network_interface_sr.cpp:11919-11990`, `util_cs.c:999-1007, 1188-1217`, `oos_file.cpp:1150-1162`.
- **Compatibility and build:** `release_string.c:440-610`, `network_interface_sr.cpp:679`, `sa/CMakeLists.txt`, `cs/CMakeLists.txt`, `.github/workflows/check.yml`, `.github/workflows/codestyle.sh`, `msg/en_US.utf8/utils.msg:755-778`.
- **Other consumers:** `src/win_tools/cubridtray/*`, `cm_common/`, the cubridmanager submodule, and shell testcases in `/home/vimkim/gh/cubrid-testcases-private-ex`.
- **Tests:** `unit_tests/oos/test_oos_spacedb.cpp`, `unit_tests/oos/CMakeLists.txt`, `unit_tests/oos/AGENTS.md`, `unit_tests/oos/test_oos_common.hpp:52-93`.

## Invariants checked
- **I1:** Every array sized `SPACEDB_FILE_COUNT` and every loop over it agree on 6 entries in the producer, the wire format, the consumer and the printer.
- **I2:** `TOTAL` is the sum of every category before it, OOS included.
- **I3:** A FILE_OOS file is counted exactly once, through the permanent file tracker and never through the temp cache.
- **I4:** `file_type_strings` names categories in `SPACEDB_FILE_TYPE` order and has exactly `SPACEDB_FILE_COUNT` entries.
- **I5:** The new code compiles in every target that builds it, and the code-style CI accepts it.
- **I6:** No consumer outside the engine breaks on the extra row or the renumbered values.

## Safety facts

| # | Fact | Evidence | Level |
|---|---|---|---|
| S1 | `util_cs.c` compiles as C++ in both targets, so `static_assert` is valid. In `sa/CMakeLists.txt`, line 684 lists it in the `SET_SOURCE_FILES_PROPERTIES` block that line 735 marks `LANGUAGE CXX`. In `cs/CMakeLists.txt`, line 523 lists it in the block that line 564 marks `LANGUAGE CXX`. There is no other build of this file (grep of the CMake files; `win/CMakeLists.txt` builds only `ctrlservice`). The same construct already exists without INDENT-OFF markers in other `.c` files, e.g. `heap_file.c:297-302`, `btree_sort.c:112` and `system_parameter.c:5900`. | source | 2 |
| S2 | The code-style CI accepts the patch. I ran the CI formatter commands on scratch copies: `indent -npro -l120 -lc120` (local GNU indent 2.2.11, the version CI pins at `check.yml:100`) on `util_cs.c`, `file_manager.c` and `storage_common.h`, and the `astyle` command from `codestyle.sh` on `test_oos_spacedb.cpp`. Every diff was empty, and astyle reported "Unchanged" for the test file. The `static_assert` needs no INDENT-OFF markers. There are no unexplained indentation-only changes. Limit: my local astyle may differ from the version on ubuntu-24.04. | executed formatter | 4 |
| S3 | All 6 entries line up from server to screen. The server fills them in `file_spacedb` (`file_manager.c:8093, 8108`). The wire format packs and unpacks the same number of fields (`object_representation.c:6168, 6213, 6294`). Both ends use `files[SPACEDB_FILE_COUNT]` (`network_interface_sr.cpp:11923`, `util_cs.c:994`). The printer loops `i < SPACEDB_FILE_COUNT` over `file_type_strings` (`util_cs.c:1209-1212`), which has 6 entries enforced by the `static_assert` at `util_cs.c:1006`. Its order INDEX, HEAP, OOS, SYSTEM, TEMP, "-" matches the enum at `storage_common.h:595-602`. | source | 3 |
| S4 | `TOTAL` includes OOS. The sum loop at `file_manager.c:8108` runs `i < SPACEDB_TOTAL_FILE` (now 5), so OOS at index 2 is added. The tracker callback writes only index 0-3 (`file_manager.c:12546-12571`), and the TEMP slot is filled before the tracker walk (8096). | source | 3 |
| S5 | FILE_OOS is never a temp file. It is created at only one place, `oos_file.cpp:1156-1157`, with the literal `false /* is_temp */` (grep finds no other `file_create` for FILE_OOS). `file_create` registers non-temp files in the tracker (`file_manager.c:3822-3830`). Only temp files update `file_Tempcache.spacedb_temp` (3833-3838, 4269-4272). So OOS pages reach spacedb only through `file_tracker_map` and land in index 2 once. They cannot be double-counted or miscounted as TEMP. | source | 3 |
| S6 | No `SPACEDB_FILE_TYPE` value is stored on disk, in the log or in a replication stream. A grep of `src/`, `cm_common/` and `unit_tests/` finds the enum only in `file_manager.c`, `object_representation.c`, `network_interface_{cl,sr}`, `util_cs.c` and the new test. Renumbering SYSTEM, TEMP and TOTAL affects only in-memory arrays and the spacedb reply. | source | 2 |
| S7 | A mixed-version client and server is limited to unreleased 11.5 development builds. `rel_get_net_compatible` (`release_string.c:494`) rejects a different major or minor version (564-573). Patch-level differences pass through the single `{10,0,0}` entry of `net_incompatible_versions` (465). OOS landed in `68a9c7766f` (2026-11-20). No tag contains it, it is not an ancestor of `origin/release/11.4`, and `origin` has no `release/11.5` branch. `VERSION` is 11.5.0. So no shipped binary uses the 5-entry reply with OOS in it. | git and source | 2 |
| S8 | CUBRID Manager Server (cubridmanager submodule) is safe. Locally the submodule is not checked out (`git submodule status` shows `-f171973…`). I read the pinned commit's `server/src/cm_cmd_exec.{cpp,h}` with a read-only GitHub API fetch. It runs `spacedb … --size-unit PAGE -p` and keeps a file row only if it starts with INDEX, HEAP, SYSTEM or TEMP (`is_valid_file_description`, pinned `cm_cmd_exec.cpp:1034-1043`). It stores rows in `fileSpaceDescriptions[4]` (`.h:43`) with a bound check (`.cpp:1756`). The new "OOS" row matches none of those prefixes and is skipped, so nothing overflows. "OOS" is also a safe name for this reason: a name such as "HEAP_OOS" would pass the `strncmp(...,"HEAP",4)` filter. The older local copy (`/home/vimkim/gh/cb/cubrid/cubridmanager` @ aee6665) has the same filter but no bound check. Even there, the 4 matching rows stay at 4. | fetched source | 2 |
| S9 | No other consumer reads the file rows. `cm_common/` has no spacedb reference (case-insensitive grep). `cubridtray` (`src/win_tools/cubridtray/SHOWRUNDB.CPP:131`, `MESSAGE1.H:261`) runs a legacy `spacedb.exe -cs` without `-p`, reads only volume data, and is not built by CMake. `diagdb` and `checkdb` do not use SPACEDB_*. `utils.msg` format 43 is `%1$-10s`, which fits "OOS". The type names are not localized. | source | 2 |

## Shared challenge answer: consumers of enum order, count or row layout
1. **`file_spacedb`, the tracker callback and the `TOTAL` sum:** safe by S3, S4 and S5.
2. **`or_packed_spacedb_size`, `or_pack_spacedb` and `or_unpack_spacedb`:** they loop over `SPACEDB_FILE_COUNT` on both sides, so a client and server built from the same source agree (S3).
3. **Arrays sized by `SPACEDB_FILE_COUNT`:** `netsr_spacedb` (`network_interface_sr.cpp:11923`), `spacedb()` (`util_cs.c:994`) and the test. All are sized from the macro.
4. **`netcl_spacedb` across versions:** the wire format has no version tag or length check. `or_unpack_spacedb` does not compare against `data_reply_size`, and `netcl` only has a debug `assert` at `network_interface_cl.c:11548`. Mixing 11.5.x builds from before and after this PR would cause:
   - a new client with an old server: a 16-byte read past the end of the reply buffer;
   - an old client with a new server: rows shifted by one in a release build, or the assert firing in a debug build.

   This is reachable only between unreleased 11.5 development builds (S7). It is noted as P3 candidate C2.
5. **`spacedb -p` text output, read by CMS:** safe by S8. It drops the OOS row, so CUBRID Manager will no longer show OOS pages at all. Before this PR they were inside HEAP.
6. **`spacedb -p` text output, read by cubridtray, cm_common, diagdb and checkdb:** not affected (S9).
7. **`spacedb -p` text output, read by shell testcases:** most are safe. `bug_bts_15260` and `bug_bts_15930` `grep "INDEX"`, `cbrd_25180` uses `grep -w "TEMP"`, `bug_bts_16672_1` uses `tail -n 2 | grep '-'` on the total row, and `_03_multiple_volume` reads volume rows. The exception is `cbrd_20644` (candidate C1 below).

## Candidate findings

**C1 (proposed P2; testcase repo, not engine; source only, not reproduced).** Shell testcase `develop/shell/_06_issues/_17_1h/cbrd_20644` may report NOK on the new OOS row.
- **Location:** `cbrd_20644.sh:43,59-66` in `/home/vimkim/gh/cubrid-testcases-private-ex/develop/...`, triggered by the new `"OOS"` row from `util_cs.c:1003`.
- **Mechanism:** the testcase copies the "Detailed space description for files" section to `file.txt` and moves TEMP rows out. It removes letters and then requires every remaining number to be greater than 0, so every non-TEMP row, now including OOS, must be non-zero in all columns.
- **Precondition:** its `insert.sql` inserts about 131k rows of `rpad('a',8000,' ')` with `enable_string_compression=no`. Whether those values go out of row depends on `oos_trigger_threshold`, whose default is 0 (`system_parameter.c:5848-5859`); I did not trace what 0 means. If no OOS file exists, or the OOS file has 0 reserved pages, the row contains a 0 and the testcase reports NOK.
- **Cause:** this PR adds the row. Before the PR, OOS pages were folded into HEAP, which is non-zero.
- **Coverage gap:** the TC branch `/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27350` (commits fc37d6c55 and 19d218d00) updates `issue_11161_volume` and adds `cbrd_27350`. Its copy of `cbrd_20644.sh` is identical to develop's.
- **Cheapest decisive check:** run `cbrd_20644` with the built binary (cubrid-test-shell-run), or run `cubrid spacedb --size-unit=PAGE -p` after `insert.sql` and check the OOS row for zeros.
- **Evidence:** level 2.

**C2 (proposed P3, informational; source only).** The spacedb reply has no version tag or length check, so 11.5 development builds from before and after this PR misparse each other's reply.
- **Location:** `object_representation.c:6292-6303` (unpack loop) and `network_interface_cl.c:11541-11548`.
- **Failure:** a new client reads 16 bytes past the end of the malloc'd reply from an old server. A release-build old client shows shifted rows.
- **Precondition:** two 11.5.0 builds with the same release version but from either side of this PR. No released version is affected (S7).
- **Cause:** the design predates this PR; changing the count from 5 to 6 exposes it.
- **Fix direction:** none required for an unreleased protocol. Optionally, `or_unpack_spacedb` could check its result against `data_reply_size` in release builds.
- **Evidence:** level 2.

**Style notes (not defects):**
- The test hard-codes enum values (`EXPECT_EQ (SPACEDB_SYSTEM_FILE, 3)` etc., `test_oos_spacedb.cpp:94-100`). These only repeat the header. The real order requirement, strings matching the enum, is already enforced by the `static_assert`.
- `PackUnpackKeepsEveryFileCategory` is a symmetric round trip over `SPACEDB_FILE_COUNT`. It would also pass with 5 categories, so it guards against pack and unpack falling out of step, not anything specific to OOS.

## Unit test quality
- **It exercises production code.** It calls the real `file_spacedb` and real `or_packed_spacedb_size`, `or_pack_spacedb` and `or_unpack_spacedb`, and creates a real OOS file through `oos_create_file`, which reaches `file_create(FILE_OOS, is_temp=false)`.
- **It would fail on the base.** Without `SPACEDB_OOS_FILE` it does not compile. With the base mapping (FILE_OOS counted as HEAP), `OosFileIsCountedUnderOosNotHeap` fails: the OOS file count does not rise and the HEAP counts change.
- **The user-pages comparison is consistent.** `file_get_num_user_pages` and the spacedb count both come from `fhead->n_page_user`.
- **It follows `unit_tests/oos/AGENTS.md`.**
  - Own `main` with `ServerEnv`.
  - Listed in `SA_MODE_TESTS` (CMake line 58) and registered with `add_test`.
  - Has `FIXTURES_REQUIRED OOS_DB`, `RESOURCE_LOCK OOS_SHARED_UNITTESTDB` and `TIMEOUT 30`, like its sibling tests.
  - Uses the documented `bridge_oos_get_max_chunk_size_within_page` pattern.
- **Cleanup is correct.** The test calls `oos_remove_file`, and `ServerEnv::StopServer` runs `oos_test_remove_created_files`, commits and shuts down (`test_oos_common.hpp:82-91`), so no orphan file is left in the shared database.
- **Determinism:** the before/after comparison is safe because SA mode has no concurrent file creation and the resource lock runs the tests one at a time.
- **Gap:** no automated test covers the text output of `util_cs.c` (the new OOS row). The `static_assert` covers only the array length and order.

## Cleared risks and rejected hypotheses
- **`static_assert` breaks the build or CI:** rejected (S1, S2).
- **OOS pages are double-counted between the tracker and the temp cache:** rejected (S5).
- **`TOTAL` leaves out OOS:** rejected (S4).
- **Arrays overflow because the count changed:** rejected; every site is sized from the macro (S3).
- **The enum value is persisted on disk:** rejected (S6).
- **CMS array overflow:** rejected because the filter drops "OOS", and the pinned version also has a bound check (S8).
- **cubridtray, cm_common, diagdb or checkdb parse the file rows:** rejected (S9).
- **Released-version client/server mismatch:** rejected because no released version contains OOS and network compatibility requires the same major and minor version (S7).

## Unresolved questions
1. **C1 (cbrd_20644 zero values):** run the single testcase against this build.
2. **How long an OOS row will stay out of CUBRID Manager (S8):** it is product scope, not an engine defect. The fix would be in cubrid-manager-server: accept "OOS" and raise `FILES_DESCRIPTION_NUM_LINES` to 5.
3. **Execution of `test_oos_spacedb`:** not run by me. The cheapest check is `ctest --test-dir <build> -R test_oos_spacedb` after the coordinator's build and a scratch install.

## Coverage and budget
- **Coverage:** complete for all four assignments.
- **Budget:** about 38 tool calls, within the target of about 40. No builds, servers or databases were started.

Evidence: the pinned cubridmanager f171973 sources (`server/src/cm_cmd_exec.{cpp,h}`) were fetched read-only and are kept in the local review run directory, not in this repository.
