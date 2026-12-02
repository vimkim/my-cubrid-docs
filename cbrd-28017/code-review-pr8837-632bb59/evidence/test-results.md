# Test evidence: PR #8837, attempt 3, head `632bb59a78ebe8faad1fb128734c3df4a7d4c94a`

These are excerpts from the coordinator's runs. Build: preset `debug_gcc` (GCC Debug, `UNIT_TEST_OOS=ON`), 2026-12-02, in a detached review worktree. The full raw logs stay in the local review run directory.

## Rebase check

- `git range-diff 7bfcaf7c8c..9d4dd29372 fc874e82ad..632bb59a78`: see [range-diff.txt](range-diff.txt). Only context lines differ.
- The +/- lines of `git diff 7bfcaf7c8c 9d4dd29372` and `git diff fc874e82ad 632bb59a78`: 218 lines each, and `diff` exits 0.

## Standard build: blocked by the pre-existing develop compile break (B1, tracked by #8895)

```text
FAILED: unit_tests/oos/CMakeFiles/test_oos_vacuum_server.dir/test_oos_vacuum_server.cpp.o 
/home/vimkim/gh/cb/CBRD-28017-pr-8837-a2/unit_tests/oos/test_oos_vacuum_server.cpp:1243:35: error: too few arguments to function ‘int heap_alloc_new_pages(THREAD_ENTRY*, HFID*, int, VPID*, PGBUF_WATCHER*, cubstorage::bestspace*)’
FAILED: unit_tests/oos/CMakeFiles/test_oos_real_vacuum_server.dir/test_oos_real_vacuum_server.cpp.o 
/home/vimkim/gh/cb/CBRD-28017-pr-8837-a2/unit_tests/oos/test_oos_real_vacuum_server.cpp:1048:35: error: too few arguments to function ‘int heap_alloc_new_pages(THREAD_ENTRY*, HFID*, int, VPID*, PGBUF_WATCHER*, cubstorage::bestspace*)’
/home/vimkim/gh/cb/CBRD-28017-pr-8837-a2/unit_tests/oos/test_oos_real_vacuum_server.cpp:1096:54: error: too few arguments to function ‘int heap_alloc_new_pages(THREAD_ENTRY*, HFID*, int, VPID*, PGBUF_WATCHER*, cubstorage::bestspace*)’
/home/vimkim/gh/cb/CBRD-28017-pr-8837-a2/unit_tests/oos/test_oos_real_vacuum_server.cpp:1431:39: error: too few arguments to function ‘int heap_alloc_new_pages(THREAD_ENTRY*, HFID*, int, VPID*, PGBUF_WATCHER*, cubstorage::bestspace*)’
exit=1
```

## Full OOS ctest, serial

Command: `ctest -R oos`

```text
 1/80 Test  #1: test_oos_sql_log_cache ........................   Passed    0.08 sec
 2/80 Test  #2: oos_setup_db ..................................   Passed    2.61 sec
 3/80 Test #26: test_oos ......................................   Passed    0.20 sec
 4/80 Test #27: test_oos_boundaries ...........................   Passed    0.54 sec
 5/80 Test #28: test_oos_delete ...............................   Passed    0.51 sec
 6/80 Test #29: test_oos_reclaim ..............................   Passed    0.80 sec
 7/80 Test #30: test_oos_identity_stamp .......................   Passed    0.16 sec
 8/80 Test #31: test_oos_eager_diagnostics ....................   Passed    0.16 sec
 9/80 Test #33: test_oos_remove_file ..........................   Passed    0.14 sec
10/80 Test #34: test_oos_bestspace ............................   Passed    0.18 sec
11/80 Test #35: test_oos_growth_sweep .........................   Passed    0.22 sec
12/80 Test #40: test_oos_server ...............................   Passed    4.36 sec
13/80 Test #41: test_oos_delete_server ........................   Passed    1.31 sec
14/80 Test #42: test_oos_remove_file_server ...................   Passed    1.31 sec
15/80 Test #43: test_oos_mock_vacuum_server ...................   Passed    2.30 sec
16/80 Test #44: test_oos_vacuum_server ........................***Exception: SegFault  0.02 sec
17/80 Test #45: test_oos_real_vacuum_rows .....................***Failed    0.01 sec
18/80 Test #46: test_oos_real_vacuum_snapshots ................***Failed    0.00 sec
19/80 Test #48: test_oos_real_vacuum_latch_timeout ............***Failed    0.00 sec
20/80 Test #49: test_oos_real_vacuum_latch_timeout_retry ......***Failed    0.00 sec
21/80 Test #50: test_oos_real_vacuum_latch_timeout_shutdown ...***Failed    0.00 sec
22/80 Test #51: test_oos_real_vacuum_reclaim_fault ............***Failed    0.00 sec
23/80 Test #52: oos_setup_update_reuse_tables .................   Passed    3.30 sec
24/80 Test #53: test_oos_update_reuse_write ...................   Passed    1.44 sec
25/80 Test #54: test_oos_update_reuse_reclaim .................   Passed    6.44 sec
26/80 Test #55: test_oos_update_reuse_rollback ................   Passed    5.52 sec
27/80 Test #63: test_oos_sql_crud .............................   Passed    1.38 sec
28/80 Test #64: test_oos_sql_ddl ..............................   Passed    0.65 sec
29/80 Test #65: test_oos_sql_delete ...........................   Passed    0.48 sec
30/80 Test #66: test_oos_sql_boundary .........................   Passed    0.48 sec
31/80 Test #67: test_oos_sql_update_delete ....................   Passed    0.43 sec
32/80 Test #68: test_oos_sql_txn ..............................   Passed    0.33 sec
33/80 Test #69: test_oos_sql_bigone ...........................   Passed    0.25 sec
34/80 Test #70: test_oos_sql_eager_cleanup ....................   Passed    0.62 sec
35/80 Test #71: test_oos_sql_storage ..........................   Passed    1.21 sec
36/80 Test #72: test_oos_sql_show .............................   Passed    0.34 sec
37/80 Test #73: test_oos_sql_deferred_write_preparation .......   Passed    7.94 sec
38/80 Test #74: test_oos_sql_deferred_write_routing ...........   Passed    1.06 sec
39/80 Test #75: test_oos_sql_deferred_write_duplicates ........   Passed    0.87 sec
40/80 Test #76: test_oos_sql_deferred_write_updates ...........   Passed    2.50 sec
41/80 Test #77: test_oos_sql_visible_version ..................   Passed    0.52 sec
42/80 Test #78: test_oos_sql_ownership ........................   Passed    0.75 sec
43/80 Test #79: test_oos_sql_workspace_bytes ..................   Passed    2.98 sec
44/80 Test  #3: oos_cleanup_db ................................   Passed    0.87 sec
45/80 Test  #4: test_oos_fixture_lifecycle ....................   Passed    3.95 sec
46/80 Test  #5: test_oos_trigger_threshold ....................   Passed   29.07 sec
47/80 Test  #6: test_oos_trigger_threshold_system .............   Passed   24.89 sec
48/80 Test  #7: test_oos_trigger_threshold_replace ............   Passed   25.16 sec
49/80 Test  #8: test_oos_trigger_threshold_copy ...............   Passed    7.75 sec
50/80 Test  #9: oos_setup_no_logging_db .......................   Passed    3.51 sec
51/80 Test #32: test_oos_no_logging ...........................   Passed    1.29 sec
52/80 Test #10: oos_cleanup_no_logging_db .....................   Passed    0.40 sec
53/80 Test #11: oos_setup_recovery_db .........................   Passed    6.35 sec
54/80 Test #80: test_oos_sql_crash_recovery ...................   Passed    1.28 sec
55/80 Test #12: oos_cleanup_recovery_db .......................   Passed    0.21 sec
56/80 Test #13: oos_setup_server_crash_db .....................   Passed    5.90 sec
57/80 Test #56: test_oos_server_crash_recovery ................   Passed    3.40 sec
58/80 Test #14: oos_cleanup_server_crash_db ...................   Passed    1.21 sec
59/80 Test #15: oos_setup_serial_db ...........................   Passed    2.56 sec
60/80 Test #81: test_oos_sql_serial ...........................   Passed    0.35 sec
61/80 Test #82: test_oos_sql_serial_rollback ..................   Passed    0.32 sec
62/80 Test #16: oos_cleanup_serial_db .........................   Passed    0.20 sec
63/80 Test #17: oos_setup_format_guard_db .....................   Passed    2.39 sec
64/80 Test #19: test_oos_storage_format_guard .................   Passed    6.55 sec
65/80 Test #18: oos_cleanup_format_guard_db ...................   Passed    0.76 sec
66/80 Test #20: oos_setup_concurrent_db .......................   Passed    3.72 sec
67/80 Test #22: test_oos_concurrent_insert_1 ..................   Passed   12.36 sec
68/80 Test #23: test_oos_concurrent_insert_2 ..................   Passed   10.95 sec
69/80 Test #24: test_oos_concurrent_insert_3 ..................   Passed   11.54 sec
70/80 Test #21: oos_cleanup_concurrent_db .....................   Passed    0.45 sec
71/80 Test #25: test_oos_concurrent_insert_driver .............   Passed    0.35 sec
72/80 Test #36: test_oos_record_flags .........................   Passed    0.02 sec
73/80 Test #37: test_oos_reference_errors .....................   Passed    0.03 sec
74/80 Test #39: test_oos_tde_gate .............................   Passed    0.02 sec
75/80 Test #57: test_oos_workspace_loader .....................   Passed   14.73 sec
76/80 Test #58: test_oos_workspace_insert .....................   Passed   15.34 sec
77/80 Test #59: test_oos_workspace_storage_policy .............   Passed   22.88 sec
78/80 Test #60: test_oos_workspace_update .....................   Passed   23.81 sec
79/80 Test #61: test_oos_workspace_load_failure ...............   Passed   19.26 sec
80/80 Test #62: test_oos_workspace_lob ........................   Passed   28.73 sec
91% tests passed, 7 tests failed out of 80
	 44 - test_oos_vacuum_server (SEGFAULT)
	 45 - test_oos_real_vacuum_rows (Failed)
	 46 - test_oos_real_vacuum_snapshots (Failed)
	 48 - test_oos_real_vacuum_latch_timeout (Failed)
	 49 - test_oos_real_vacuum_latch_timeout_retry (Failed)
	 50 - test_oos_real_vacuum_latch_timeout_shutdown (Failed)
	 51 - test_oos_real_vacuum_reclaim_fault (Failed)
exit=8
```

All 7 failures run `bin/test_oos_vacuum_server` or `bin/test_oos_real_vacuum_server`. B1 keeps these from rebuilding, so the binaries are stale leftovers built at 22:21 on the attempt-2 base. `bin/test_oos_growth_sweep` was rebuilt at 22:48.

## New tests, run directly

```text
[       OK ] OosGrowthSweepTest.HeaderFixInterruptFailsInsertWithoutGrowth (25 ms)
[       OK ] OosGrowthSweepTest.HeaderFixLatchTimeoutFailsInsertWithoutGrowth (13 ms)
[       OK ] OosGrowthSweepTest.HeaderFixGenericErrorFailsInsertWithoutGrowth (9 ms)
[       OK ] OosGrowthSweepTest.HeaderRefixInterruptFailsInsertWithoutGrowth (26 ms)
[       OK ] OosGrowthSweepTest.HeaderRefixLatchTimeoutFailsInsertWithoutGrowth (22 ms)
[  PASSED  ] 5 tests.
binary_exit=0
exit=0
```
