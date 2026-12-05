**Round 2 report for PR #8958, head 7471135ac9 (delta 9e26fa7f27..7471135ac9)**

No P0, P1 or P2 found. There are three P3 items. I read the code only. I did not build or run anything.

## Q1. Does errno still hold `wait_error` when `er_set_with_oserror ()` runs?

**In practice, yes.** The failed-wait path has these steps:
- `oos_file.cpp:1843` sets `errno = wait_error` and returns `ER_CSS_PTHREAD_COND_TIMEDWAIT`.
- Back in `oos_reclaim_claim_growth ()`, `err` is nonzero at `:1890`, so the `while (err == NO_ERROR)` loop ends.
- The try block exits normally. `state` is a reference, so nothing is destroyed. No `bad_alloc` is possible here, because only `oos_Reclaim_states[oos_vfid]` at `:1874` can throw, and only when `err == NO_ERROR`.
- The only call before the er_set is `pthread_mutex_unlock` at `:1897`. The mutex is a default type (`:166` and `:299`). On this host's glibc 2.34 (`ldd --version`), unlock of a normal mutex does not write errno. glibc's unlock uses a raw futex syscall (from memory of glibc, not read locally).
- `er_set_internal` reads errno at `src/base/error_manager.c:1469`. Before that it only checks `er_Hasalready_initiated` and fetches the thread-local context at `:1462`. Neither calls a syscall. The `strerror` text is appended at `:1531-1535`.

**Message arguments: none are expected.** The message is `812 pthread_cond_timedwait() failed.` in `msg/en_US.utf8/cubrid.msg:885`. The ko_KR text at `msg/ko_KR.utf8/cubrid.msg:885` has no specifiers either. `num_args = 0` is correct and matches `page_buffer.c:8111` and `thread_entry.cpp:634`.

**P3, introduced by the delta (confidence medium).** POSIX does not guarantee that errno survives a successful `pthread_mutex_unlock`. The fix sets errno in a callee and relies on it across the caller's unlock. A sanitizer interposer or another libc could break this without any compiler warning. A more robust form keeps the code in a local variable or out-parameter and assigns `errno` just before `er_set_with_oserror` at `:1906`.

**P3, context.** The only production caller, `oos_alloc_page_with_reclaim ()`, absorbs the failure. It calls `oos_warn` and then `er_clear ()` at `:2195`, and allocates without the gate. So the fix only improves the error-log line, which `er_set_internal` writes before `er_clear`. The failed-wait path is also close to unreachable: `timeval_add_msec` and `timeval_to_timespec` (`porting.c:2159-2188`) always produce a valid timespec. No test covers this path.

## Q2. Do the test changes remove the double-read flake without adding a new one?

**The double read is gone.** `wait_for_growth_waiter ()` (`test_oos_growth_sweep.cpp:165-180`) and the inline loop at `:271-282` now return the first nonzero count the loop read. The waiter alternates between a check (the mutex is released and the count is 0 for microseconds) and a 100 ms wait (count 1). The loop therefore sees 1 with near-certainty.

**Can the loop legitimately return something other than 1?**
- **More than 1:** no. Each test has at most one waiter at a time. In the interrupt test, the first waiter has finished before `next_grower` starts. `EXPECT_EQ (...waiter_count (), 0)` at `:317` is a single read after the thread has finished, so it is stable.
- **A stale count:** unlikely. `oos_Test_reclaim_waiters` (`oos_file.cpp:199`) is never reset, but it does not need to be. `fetch_add` and `fetch_sub` bracket only the timed wait (`:1832-1836`), so they always balance. Every waiter test joins its thread before it ends.
- **0:** only if the waiter has already returned, or the deadline passes. The deadline is 5 s in the helper and 1 s at `:272`.

**P3, not introduced by the delta.** The 1 s deadline in `ConcurrentGrowerWaitsForActiveSweep` (`:272`) fails the test only if the waiter thread takes more than 1 s to start. That is very unlikely, and the helper's 5 s deadline is safer.

**P3, not introduced by the delta (confidence high).** The `ASSERT_EQ` at `:303` returns from the test with the waiter still blocked. The lock is never released and no interrupt is raised, so the `std::async` future destructor blocks. A failure then shows as a ctest TIMEOUT (30 s, `unit_tests/oos/CMakeLists.txt:377-378`) instead of the assertion message. The same applies to the `ASSERT_EQ` at `:307`. A scope guard that calls `oos_test_reclaim_release_sweep` and `raise_interrupt` would turn a hang into a clean failure.

**Is the `< 1000 ms` bound risky? Low risk.**
- Worst-case nominal latency is about 100 ms, one wait period. The sequence is check, wait 100 ms, check, wait 100 ms, and so on.
- The measured interval (`:305-313`) starts before `raise_interrupt ()`. It ends when the main thread wakes from `wait_for`. It includes `er_set` (a log write) and the thread exit.
- That leaves roughly 9x margin, and `EXPECT_LT` is non-fatal. It could flake only if one thread is delayed for several hundred ms. That is conceivable under cgroup CPU throttling or heavy `ctest -j` load, but the SA tests are serialized by `RESOURCE_LOCK OOS_SHARED_UNITTESTDB`. Confidence that it flakes: low.

**Checked and fine.** In SA_MODE the `check_interrupt` flag is a plain global. `CUB_THREAD_LOCAL` is empty outside CS_MODE with `MULTI_CONN_TO_A_SERVER` (`db_multi_threads_connections.h:55-59`, `transaction_cl.c:70`). So `logtb_set_check_interrupt (thread_p, false)` on the main thread is visible to the waiter thread in `GrowerThatIgnoresInterruptsWaitsForTheRelease`.

## Q3. Regression in the non-test code path versus 9e26fa7f27?

None. The only non-test change is the early-return restructuring plus `errno = wait_error` in `oos_reclaim_wait_growth_locked ()` (`:1838-1844`).
- **Wake or timeout:** returns `NO_ERROR`, as before.
- **Failed wait:** returns the same code. The only difference is that errno is now deliberate. On `EINVAL`, glibc returns before releasing the mutex, so the unlock at `:1897` is still correct.
- **Interrupt path:** unchanged. It uses `er_set`, which does not read errno.
- **`bad_alloc`:** unchanged. It can only occur with `err == NO_ERROR`, so it returns `NO_ERROR` with `claimed == false`.
- **Test counter:** the `fetch_add` and `fetch_sub` around the wait are unchanged.

**One side effect:** errno stays set to the wait's error after return. No code on this path reads it afterwards.

Relevant files:
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/storage/oos_file.cpp` (`:1815-1909`, `:2171-2200`)
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/unit_tests/oos/test_oos_growth_sweep.cpp`
- `/home/vimkim/gh/cb/CBRD-28036-pr-8958/src/base/error_manager.c`