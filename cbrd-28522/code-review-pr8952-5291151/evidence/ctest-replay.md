# Coordinator replay: ctest of the two new entries

Build: the author's `CBRD-28522` worktree build `build_preset_debug_gcc` (preset `debug_gcc`, `-DUNIT_TEST_OOS=ON`). The worktree was clean at 529115135b1a1011a0defc179fe66522a72a1b56. Its generated `unit_tests/oos/CTestTestfile.cmake` cites `CMakeLists.txt` lines 417 and 468, which match the pinned head. The PR body says #8895 (CBRD-28605) was applied temporarily to compile the unit tests. This PR does not change the test source.

Command: `ctest -R '^test_oos_real_vacuum_(latch_timeout_)?notify$' [--output-on-failure | -V]`, with `CUBRID` and `CUBRID_DATABASES` set to that worktree's own scratch install and databases. Exit 0 both runs.

```
Test project <CBRD-28522>/build_preset_debug_gcc
1/4 Test  #2: oos_setup_db ................................   Passed    4.78 sec
2/4 Test #47: test_oos_real_vacuum_notify .................   Passed    2.33 sec
3/4 Test #51: test_oos_real_vacuum_latch_timeout_notify ...   Passed    7.32 sec
4/4 Test  #3: oos_cleanup_db ..............................   Passed    0.55 sec
100% tests passed, 0 tests failed out of 4
Total Test time (real) =  14.99 sec

47: [       OK ] OosRealVacuum.NotifyOlderThanBlockOldestKeepsBlockOrderAndDrains (833 ms)
47: [       OK ] OosRealVacuum.NotificationOnlyBlockIsProducedAndVacuumed (891 ms)
47: [  PASSED  ] 2 tests.
51: [       OK ] OosRealVacuumHeaderHeld.UpdateNotificationDeferredWhileHeaderHeldThenReclaimed (1209 ms)
51: [CBRD-27953] notification and unrelated row: block 60 interrupted 1 times, unrelated row removed while held 1, dropped chain kept while held 1, reclaimed after release 1
51: [       OK ] OosRealVacuumHeaderHeld.UpdateNotificationDeferralLeavesRestOfBlockToVacuum (1441 ms)
51: [CBRD-27953] two notifications: block 65 interrupted 2 times, 2 deferred lookups, dropped chains kept while held 1, reclaimed after release 1
51: [       OK ] OosRealVacuumHeaderHeld.FailingHeapNotificationsCostOneLookupPerRun (2437 ms)
51: [  PASSED  ] 3 tests.
The following tests passed:
100% tests passed, 0 tests failed out of 4
```
