# Test evidence: PR #8837, head `9316071c5f5542cdf93fa517376aa26d1d28f99e`

These are excerpts from the coordinator's runs. Build: preset `debug_gcc` (GCC Debug, `UNIT_TEST_OOS=ON`), 2026-11-30. The full raw logs stay in the local review run directory.

## New tests, verbose

Command: `ctest -V -R "oos_setup_db|oos_cleanup_db|test_oos_growth_sweep"`

```text
30: [ RUN      ] OosGrowthSweepTest.HeaderFixInterruptFailsInsertWithoutGrowth
30: [       OK ] OosGrowthSweepTest.HeaderFixInterruptFailsInsertWithoutGrowth (15 ms)
30: [ RUN      ] OosGrowthSweepTest.HeaderFixLatchTimeoutFailsInsertWithoutGrowth
30: [       OK ] OosGrowthSweepTest.HeaderFixLatchTimeoutFailsInsertWithoutGrowth (4 ms)
30: [ RUN      ] OosGrowthSweepTest.HeaderFixGenericErrorFailsInsertWithoutGrowth
30: [       OK ] OosGrowthSweepTest.HeaderFixGenericErrorFailsInsertWithoutGrowth (4 ms)
30: [  PASSED  ] 19 tests.
The following tests passed:
100% tests passed, 0 tests failed out of 3
exit=0
```

## Full OOS ctest, serial, after reconfigure

Command: `ctest -R oos`

```text
 1/73 Test  #1: test_oos_sql_log_cache ........................   Passed    0.02 sec
 2/73 Test  #2: oos_setup_db ..................................   Passed    3.15 sec
 3/73 Test #22: test_oos ......................................   Passed    0.83 sec
 4/73 Test #23: test_oos_delete ...............................   Passed    0.70 sec
 5/73 Test #24: test_oos_reclaim ..............................   Passed    0.16 sec
 6/73 Test #25: test_oos_identity_stamp .......................   Passed    0.21 sec
 7/73 Test #26: test_oos_eager_diagnostics ....................   Passed    0.21 sec
 8/73 Test #28: test_oos_remove_file ..........................   Passed    0.16 sec
 9/73 Test #29: test_oos_bestspace ............................   Passed    0.20 sec
10/73 Test #30: test_oos_growth_sweep .........................   Passed    1.31 sec
11/73 Test #35: test_oos_server ...............................   Passed    5.38 sec
12/73 Test #36: test_oos_delete_server ........................   Passed    1.30 sec
13/73 Test #37: test_oos_remove_file_server ...................   Passed    1.31 sec
14/73 Test #38: test_oos_mock_vacuum_server ...................   Passed    1.30 sec
15/73 Test #39: test_oos_vacuum_server ........................   Passed    1.30 sec
16/73 Test #40: test_oos_real_vacuum_rows .....................   Passed    4.32 sec
17/73 Test #41: test_oos_real_vacuum_snapshots ................   Passed   14.31 sec
18/73 Test #42: test_oos_real_vacuum_latch_timeout ............   Passed   20.33 sec
19/73 Test #43: test_oos_real_vacuum_latch_timeout_retry ......   Passed   17.42 sec
20/73 Test #44: test_oos_real_vacuum_latch_timeout_shutdown ...   Passed    2.57 sec
21/73 Test #45: oos_setup_update_reuse_tables .................   Passed    3.35 sec
22/73 Test #46: test_oos_update_reuse_write ...................   Passed    2.37 sec
23/73 Test #47: test_oos_update_reuse_reclaim .................   Passed    8.37 sec
24/73 Test #48: test_oos_update_reuse_rollback ................   Passed    6.39 sec
25/73 Test #56: test_oos_sql_crud .............................   Passed    4.22 sec
26/73 Test #57: test_oos_sql_ddl ..............................   Passed    2.91 sec
27/73 Test #58: test_oos_sql_delete ...........................   Passed    2.44 sec
28/73 Test #59: test_oos_sql_boundary .........................   Passed    1.96 sec
29/73 Test #60: test_oos_sql_update_delete ....................   Passed    3.19 sec
30/73 Test #61: test_oos_sql_txn ..............................   Passed    1.15 sec
31/73 Test #62: test_oos_sql_bigone ...........................   Passed    0.52 sec
32/73 Test #63: test_oos_sql_eager_cleanup ....................   Passed    1.75 sec
33/73 Test #64: test_oos_sql_storage ..........................   Passed    2.04 sec
34/73 Test #65: test_oos_sql_show .............................   Passed    0.24 sec
35/73 Test #66: test_oos_sql_deferred_write_preparation .......   Passed   11.90 sec
36/73 Test #67: test_oos_sql_deferred_write_routing ...........   Passed    3.42 sec
37/73 Test #68: test_oos_sql_deferred_write_duplicates ........   Passed    2.60 sec
38/73 Test #69: test_oos_sql_deferred_write_updates ...........   Passed    4.35 sec
39/73 Test #70: test_oos_sql_visible_version ..................   Passed    0.88 sec
40/73 Test #71: test_oos_sql_workspace_bytes ..................   Passed    2.13 sec
41/73 Test  #3: oos_cleanup_db ................................   Passed    0.54 sec
42/73 Test  #4: test_oos_fixture_lifecycle ....................   Passed   10.78 sec
43/73 Test  #5: oos_setup_no_logging_db .......................   Passed    6.23 sec
44/73 Test #27: test_oos_no_logging ...........................   Passed    0.57 sec
45/73 Test  #6: oos_cleanup_no_logging_db .....................   Passed    1.35 sec
46/73 Test  #7: oos_setup_recovery_db .........................   Passed    8.14 sec
47/73 Test #72: test_oos_sql_crash_recovery ...................   Passed    6.57 sec
48/73 Test  #8: oos_cleanup_recovery_db .......................   Passed    0.89 sec
49/73 Test  #9: oos_setup_server_crash_db .....................   Passed    7.40 sec
50/73 Test #49: test_oos_server_crash_recovery ................   Passed    6.67 sec
51/73 Test #10: oos_cleanup_server_crash_db ...................   Passed    1.08 sec
52/73 Test #11: oos_setup_serial_db ...........................   Passed    6.00 sec
53/73 Test #73: test_oos_sql_serial ...........................   Passed    1.41 sec
54/73 Test #74: test_oos_sql_serial_rollback ..................   Passed    1.23 sec
55/73 Test #12: oos_cleanup_serial_db .........................   Passed    1.00 sec
56/73 Test #13: oos_setup_format_guard_db .....................   Passed   11.19 sec
57/73 Test #15: test_oos_storage_format_guard .................   Passed   13.64 sec
58/73 Test #14: oos_cleanup_format_guard_db ...................   Passed    1.01 sec
59/73 Test #16: oos_setup_concurrent_db .......................   Passed   12.82 sec
60/73 Test #18: test_oos_concurrent_insert_1 ..................   Passed   40.29 sec
61/73 Test #19: test_oos_concurrent_insert_2 ..................   Passed   47.61 sec
62/73 Test #20: test_oos_concurrent_insert_3 ..................   Passed   26.05 sec
63/73 Test #17: oos_cleanup_concurrent_db .....................   Passed    0.59 sec
64/73 Test #21: test_oos_concurrent_insert_driver .............   Passed    0.32 sec
65/73 Test #31: test_oos_record_flags .........................   Passed    0.04 sec
66/73 Test #32: test_oos_reference_errors .....................   Passed    0.03 sec
67/73 Test #34: test_oos_tde_gate .............................   Passed    0.02 sec
68/73 Test #50: test_oos_workspace_loader .....................   Passed   12.73 sec
69/73 Test #51: test_oos_workspace_insert .....................   Passed   19.11 sec
70/73 Test #52: test_oos_workspace_storage_policy .............***Timeout  60.77 sec
71/73 Test #53: test_oos_workspace_update .....................   Passed   58.65 sec
72/73 Test #54: test_oos_workspace_load_failure ...............   Passed   48.57 sec
73/73 Test #55: test_oos_workspace_lob ........................***Timeout  61.82 sec
97% tests passed, 2 tests failed out of 73
	 52 - test_oos_workspace_storage_policy (Timeout)
	 55 - test_oos_workspace_lob (Timeout)
exit=8
```

During this run the host load average was about 246 on 80 cores. Both failures are the fixed 60 s ctest `TIMEOUT`.

## Recheck of the timed-out workspace tests, run directly with a 400 s limit

```text
[       OK ] OosWorkspaceTest.PartitionsOwnSeparateOosFiles (11438 ms)
[       OK ] OosWorkspaceTest.LoaderHonorsStoragePolicy (11039 ms)
[       OK ] OosWorkspaceTest.WorkspaceUpdatePreservesExternalLobFiles (9773 ms)
[       OK ] OosWorkspaceTest.PartitionMovementTransfersOwnership (12236 ms)
[  PASSED  ] 4 tests.
exit=0
```
