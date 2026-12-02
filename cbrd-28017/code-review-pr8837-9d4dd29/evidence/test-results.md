# Test evidence: PR #8837, attempt 2, head `9d4dd29372b6a82b43d0546e68a2d2a298ae9e0c`

These are excerpts from the coordinator's runs. Build: preset `debug_gcc` (GCC Debug, `UNIT_TEST_OOS=ON`), 2026-12-02, in a detached review worktree. The full raw logs stay in the local review run directory.

## Full OOS ctest, serial

Command: `ctest -R oos`

```text
 1/73 Test  #1: test_oos_sql_log_cache ........................   Passed    0.07 sec
 2/73 Test  #2: oos_setup_db ..................................   Passed    3.62 sec
 3/73 Test #22: test_oos ......................................   Passed    0.41 sec
 4/73 Test #23: test_oos_delete ...............................   Passed    0.25 sec
 5/73 Test #24: test_oos_reclaim ..............................   Passed    0.23 sec
 6/73 Test #25: test_oos_identity_stamp .......................   Passed    0.21 sec
 7/73 Test #26: test_oos_eager_diagnostics ....................   Passed    0.31 sec
 8/73 Test #28: test_oos_remove_file ..........................   Passed    0.20 sec
 9/73 Test #29: test_oos_bestspace ............................   Passed    0.23 sec
10/73 Test #30: test_oos_growth_sweep .........................   Passed    0.28 sec
11/73 Test #35: test_oos_server ...............................   Passed    5.47 sec
12/73 Test #36: test_oos_delete_server ........................   Passed    1.38 sec
13/73 Test #37: test_oos_remove_file_server ...................   Passed    1.36 sec
14/73 Test #38: test_oos_mock_vacuum_server ...................   Passed    1.37 sec
15/73 Test #39: test_oos_vacuum_server ........................   Passed    1.36 sec
16/73 Test #40: test_oos_real_vacuum_rows .....................   Passed    4.38 sec
17/73 Test #41: test_oos_real_vacuum_snapshots ................   Passed   15.38 sec
18/73 Test #42: test_oos_real_vacuum_latch_timeout ............   Passed   18.38 sec
19/73 Test #43: test_oos_real_vacuum_latch_timeout_retry ......   Passed   18.36 sec
20/73 Test #44: test_oos_real_vacuum_latch_timeout_shutdown ...   Passed    3.50 sec
21/73 Test #45: oos_setup_update_reuse_tables .................   Passed    3.45 sec
22/73 Test #46: test_oos_update_reuse_write ...................   Passed    3.37 sec
23/73 Test #47: test_oos_update_reuse_reclaim .................   Passed    8.41 sec
24/73 Test #48: test_oos_update_reuse_rollback ................   Passed    6.71 sec
25/73 Test #56: test_oos_sql_crud .............................   Passed    3.15 sec
26/73 Test #57: test_oos_sql_ddl ..............................   Passed    1.21 sec
27/73 Test #58: test_oos_sql_delete ...........................   Passed    1.73 sec
28/73 Test #59: test_oos_sql_boundary .........................   Passed    1.34 sec
29/73 Test #60: test_oos_sql_update_delete ....................   Passed    1.15 sec
30/73 Test #61: test_oos_sql_txn ..............................   Passed    0.95 sec
31/73 Test #62: test_oos_sql_bigone ...........................   Passed    0.72 sec
32/73 Test #63: test_oos_sql_eager_cleanup ....................   Passed    3.70 sec
33/73 Test #64: test_oos_sql_storage ..........................   Passed    2.91 sec
34/73 Test #65: test_oos_sql_show .............................   Passed    0.46 sec
35/73 Test #66: test_oos_sql_deferred_write_preparation .......   Passed   12.78 sec
36/73 Test #67: test_oos_sql_deferred_write_routing ...........   Passed    1.31 sec
37/73 Test #68: test_oos_sql_deferred_write_duplicates ........   Passed    1.12 sec
38/73 Test #69: test_oos_sql_deferred_write_updates ...........   Passed    1.65 sec
39/73 Test #70: test_oos_sql_visible_version ..................   Passed    0.25 sec
40/73 Test #71: test_oos_sql_workspace_bytes ..................   Passed    0.93 sec
41/73 Test  #3: oos_cleanup_db ................................   Passed    0.31 sec
42/73 Test  #4: test_oos_fixture_lifecycle ....................   Passed    1.46 sec
43/73 Test  #5: oos_setup_no_logging_db .......................   Passed    3.09 sec
44/73 Test #27: test_oos_no_logging ...........................   Passed    0.24 sec
45/73 Test  #6: oos_cleanup_no_logging_db .....................   Passed    0.25 sec
46/73 Test  #7: oos_setup_recovery_db .........................   Passed    3.51 sec
47/73 Test #72: test_oos_sql_crash_recovery ...................   Passed    1.70 sec
48/73 Test  #8: oos_cleanup_recovery_db .......................   Passed    0.23 sec
49/73 Test  #9: oos_setup_server_crash_db .....................   Passed    2.91 sec
50/73 Test #49: test_oos_server_crash_recovery ................   Passed    5.53 sec
51/73 Test #10: oos_cleanup_server_crash_db ...................   Passed    0.23 sec
52/73 Test #11: oos_setup_serial_db ...........................   Passed    1.59 sec
53/73 Test #73: test_oos_sql_serial ...........................   Passed    0.37 sec
54/73 Test #74: test_oos_sql_serial_rollback ..................   Passed    0.37 sec
55/73 Test #12: oos_cleanup_serial_db .........................   Passed    0.29 sec
56/73 Test #13: oos_setup_format_guard_db .....................   Passed    2.87 sec
57/73 Test #15: test_oos_storage_format_guard .................   Passed    4.72 sec
58/73 Test #14: oos_cleanup_format_guard_db ...................   Passed    0.23 sec
59/73 Test #16: oos_setup_concurrent_db .......................   Passed    2.87 sec
60/73 Test #18: test_oos_concurrent_insert_1 ..................   Passed   15.30 sec
61/73 Test #19: test_oos_concurrent_insert_2 ..................   Passed   10.35 sec
62/73 Test #20: test_oos_concurrent_insert_3 ..................   Passed    9.12 sec
63/73 Test #17: oos_cleanup_concurrent_db .....................   Passed    0.32 sec
64/73 Test #21: test_oos_concurrent_insert_driver .............   Passed    0.32 sec
65/73 Test #31: test_oos_record_flags .........................   Passed    0.02 sec
66/73 Test #32: test_oos_reference_errors .....................   Passed    0.02 sec
67/73 Test #34: test_oos_tde_gate .............................   Passed    0.02 sec
68/73 Test #50: test_oos_workspace_loader .....................   Passed   13.03 sec
69/73 Test #51: test_oos_workspace_insert .....................   Passed   13.25 sec
70/73 Test #52: test_oos_workspace_storage_policy .............   Passed   20.59 sec
71/73 Test #53: test_oos_workspace_update .....................   Passed   21.85 sec
72/73 Test #54: test_oos_workspace_load_failure ...............   Passed   15.74 sec
73/73 Test #55: test_oos_workspace_lob ........................   Passed   23.20 sec
100% tests passed, 0 tests failed out of 73
exit=0
```

## Re-fix probe and new tests

Script: gdb breakpoints on `oos_find_best_page_fix_header` and `oos_stats_sync_bestspace` (each prints `PROBE …` and continues). After that, every `Header*` test is run without gdb.

```text
=== HeaderFixInterruptFailsInsertWithoutGrowth
PROBE fix_header called
PROBE fix_header called
PROBE fix_header called
[       OK ] OosGrowthSweepTest.HeaderFixInterruptFailsInsertWithoutGrowth (4 ms)
[  PASSED  ] 1 test.
=== HeaderRefixInterruptFailsInsertWithoutGrowth
PROBE fix_header called
PROBE fix_header called
PROBE sync_bestspace called
PROBE fix_header called
PROBE fix_header called
PROBE sync_bestspace called
PROBE fix_header called
PROBE sync_bestspace called
PROBE fix_header called
[       OK ] OosGrowthSweepTest.HeaderRefixInterruptFailsInsertWithoutGrowth (6 ms)
[  PASSED  ] 1 test.
=== all new tests (no gdb)
[       OK ] OosGrowthSweepTest.HeaderFixInterruptFailsInsertWithoutGrowth (3 ms)
[       OK ] OosGrowthSweepTest.HeaderFixLatchTimeoutFailsInsertWithoutGrowth (3 ms)
[       OK ] OosGrowthSweepTest.HeaderFixGenericErrorFailsInsertWithoutGrowth (3 ms)
[       OK ] OosGrowthSweepTest.HeaderRefixInterruptFailsInsertWithoutGrowth (2 ms)
[       OK ] OosGrowthSweepTest.HeaderRefixLatchTimeoutFailsInsertWithoutGrowth (2 ms)
[  PASSED  ] 5 tests.
binary_exit=0
exit=0
```

How to read the `HeaderRefix` trace:

- The first `fix_header` is the setup INSERT.
- The failing INSERT runs `fix_header` (skipped by the hook), then `sync_bestspace`, then `fix_header`. That last call is the re-fix; it fails, and the INSERT stops.
- The retry INSERT runs two sync rounds and then grows.
- The `HeaderFix` trace has no sync call: the first fix fails.

## gdb script

```gdb
set pagination off
set breakpoint pending on
break oos_stats_sync_bestspace
commands
silent
printf "PROBE sync_bestspace called\n"
continue
end
break oos_find_best_page_fix_header
commands
silent
printf "PROBE fix_header called\n"
continue
end
run
quit
```
