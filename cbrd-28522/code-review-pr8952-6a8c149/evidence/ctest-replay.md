# Coordinator replay: ctest at head 6a8c149524

Build: the author's `CBRD-28522` worktree build `build_preset_debug_gcc` (preset `debug_gcc`, `-DUNIT_TEST_OOS=ON`). The worktree was clean at `6a8c149524cbd2e34d9ff8d65c88cef7536612ef`. Its generated `unit_tests/oos/CTestTestfile.cmake` was regenerated after the head's `CMakeLists.txt` (20:50:08 vs 20:50:03) and carries the new filter `...:OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord:...` with backtrace line 558, which matches the pinned head. The PR body states that #8895 (CBRD-28605) was applied temporarily to compile the unit tests. This PR does not change test or engine source.

Command (run from the build directory, with `CUBRID` and `CUBRID_DATABASES` set by the worktree's `.envrc` to its own scratch install and databases):

```
ctest -V -R '^test_oos_workspace_loader$|^test_oos_real_vacuum_(latch_timeout_)?notify$'
```

Exit status 0. Excerpt:

```
1/5 Test  #2: oos_setup_db ................................   Passed    4.47 sec
47: [       OK ] OosRealVacuum.NotifyOlderThanBlockOldestKeepsBlockOrderAndDrains (612 ms)
47: [       OK ] OosRealVacuum.NotificationOnlyBlockIsProducedAndVacuumed (626 ms)
47: [  PASSED  ] 2 tests.
2/5 Test #47: test_oos_real_vacuum_notify .................   Passed    4.65 sec
51: [       OK ] OosRealVacuumHeaderHeld.UpdateNotificationDeferredWhileHeaderHeldThenReclaimed (1871 ms)
51: [       OK ] OosRealVacuumHeaderHeld.UpdateNotificationDeferralLeavesRestOfBlockToVacuum (1830 ms)
51: [       OK ] OosRealVacuumHeaderHeld.FailingHeapNotificationsCostOneLookupPerRun (2715 ms)
51: [  PASSED  ] 3 tests.
3/5 Test #51: test_oos_real_vacuum_latch_timeout_notify ...   Passed    9.35 sec
4/5 Test  #3: oos_cleanup_db ..............................   Passed    0.98 sec
59: [       OK ] OosWorkspaceTest.StandaloneLoaderStoresOos (7112 ms)
59: [       OK ] OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord (8835 ms)
59: [       OK ] OosWorkspaceTest.LoaderPreservesForwardAndBackwardReferences (6372 ms)
59: [  PASSED  ] 3 tests.
5/5 Test #59: test_oos_workspace_loader ...................   Passed   22.35 sec
The following tests passed:
100% tests passed, 0 tests failed out of 5
Total Test time (real) =  41.80 sec
exit 0
```
