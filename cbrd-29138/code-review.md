# Code review: CUBRID/cubrid#9530 (CBRD-29138)

**Question:** does PR #9530 make `new` in the server keep the alignment of over-aligned types and free the block when a constructor throws, without a new defect?

**Result:** yes, within the inspected scope. There is no blocking defect. Two optional `P3` improvements concern the unit test and CI. One older defect next to the changed code needs its own follow-up.

| Item | Value |
|---|---|
| Pull request | [CUBRID/cubrid#9530](https://github.com/CUBRID/cubrid/pull/9530), author `YeunjunLee` |
| Review date | 2026-12-30 (Asia/Seoul) |
| Base and merge base | `391590645966b2aec335514c301c7fc8b7799692` |
| Head | `094061208eef98f3496c862272aff1eabe27c709` |
| Comparison | `git diff 391590645966b2aec335514c301c7fc8b7799692 094061208eef98f3496c862272aff1eabe27c709` (6 files, +252 / -8) |
| Patch SHA-256 | `fdb8a4d5ed9ad3e8026e68f1309e70035f9b30203822235be8c122cad36616bb` |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings` (`P0` 0, `P1` 0, `P2` 0). Two non-blocking `P3` notes.
- **Follow-up review required:** `no`. Planned coverage is complete and no material unverified risk remains.

## What the change does

- [`memory_wrapper.hpp`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/base/memory_wrapper.hpp#L84-L113) adds `operator new` and `new[]` that take `std::align_val_t`, the file and the line, and the two matching `operator delete` forms. Before, the server's `new` macro silently fell back to the form without an alignment.
- [`query_hash_join.c`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/query/query_hash_join.c#L11947-L11954) allocates one more exchange buffer than it needs from query memory, which is aligned to 16 bytes, and starts the array at the next 64-byte boundary. `pool_area` keeps the pointer to free.
- A new Catch2 test, `unit_tests/memory_wrapper`, checks both behaviors.

## Optional improvements (P3, non-blocking)

### SYS-1: the unit test does not cover the array `operator delete` forms or the monitor-on path

- **Location:** [`test_memory_wrapper.cpp`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/unit_tests/memory_wrapper/test_memory_wrapper.cpp#L97-L114), `construct_and_throw`. It only throws from a scalar `new`, and the monitor stays off.
- **Evidence:** with both array `operator delete` placement forms removed from a copy of the header, the test still passes (130 of 130 assertions, exit 0). The coordinator repeated this.
- **Impact:** a test gap only. A separate probe shows that the current code is correct for arrays and with the monitor on.
- **Suggestion:** add a throwing `new T[n]` case and one pass with the monitor on.

### SYS-2: the check does not run in CI

- **Location:** [`docs/build.md`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/docs/build.md#unit-tests): no CI workflow configures `UNIT_TESTS` or runs `ctest`.
- **Gap:** the acceptance criteria of CBRD-29138 ask for a check that runs in CI. The PR description states this limit openly.
- **Mitigation:** with the new overloads in place, the compiler picks the aligned form for every new call site.
- **Suggestion:** add the CI step in a separate change, or record in the issue that this criterion moves elsewhere.

## Older defect, not introduced by this PR

### PRE-1: NULL exchange lanes are dereferenced when memory runs out

- **Location:** [`hjoin_probe_ensure_exch`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/query/query_hash_join.c#L6608-L6636), from commit `19d436cc485` (CBRD-28345). The base has the same lines.
- **Failure:** the server's `new` returns NULL and does not throw. The code catches `std::bad_alloc` and tests only `exch`. If the `lanes` allocation fails, `exch->lanes[l].lane_id = l` writes through NULL. If `new hjoin_probe_exch ()` fails, the next statement does.
- **Evidence:** source argument, found independently by both reviewers and confirmed by the coordinator. Nobody injected an allocation failure.
- **Same pattern:** the queue in [`px_query_executor.cpp`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/query/parallel/px_query_execute/px_query_executor.cpp#L46) has no NULL check.
- **Where it fits:** CBRD-29093 covers the difference between a server `new` that returns NULL and one that throws.

## Safety facts

Evidence levels: 2 is source locations, 3 is a complete source argument, 4 is a run of the real code, 5 is the running database.

| Fact | Evidence | Level |
|---|---|---|
| Six call sites now use the aligned form: `query_hash_join.c` lines 3853, 5001, 6612, 11939, 11940, and `px_query_executor.cpp` line 46 | Compiled with the new forms marked deprecated | 4 |
| The monitor's 16-byte record never overlaps an aligned object | [`cub_aligned_alloc`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/base/memory_cwrapper.h#L216-L250) asks for `size + 16`. A probe with alignments up to 65536, arrays, throwing constructors and 8 threads ended with a usage difference of 0 | 4 |
| Every aligned block is freed through `cub_free` | Ordinary and placement `operator delete` both reach the replaced global forms in `memory_wrapper.cpp` | 4 |
| The aligned pool fits in `pool_area` | The shift is at most 63 bytes and the spare element is 64 bytes. All 64 base offsets with 1 to 64 buffers passed | 4 |
| `pool_area` is freed once, with the pointer that the allocator returned | One free, in [`hjoin_px_exchange_destroy`](https://github.com/CUBRID/cubrid/blob/094061208eef98f3496c862272aff1eabe27c709/src/query/query_hash_join.c#L12565-L12577), after the workers have stopped | 5 |
| No other over-aligned server object is under-aligned | See the next section | 3 to 4 |

### Is any over-aligned server object still under-aligned?

Two reviewers answered this separately, with different models. Both dumped the class layouts of the server translation units (340 and 342 files), listed each type with an alignment above 16, and traced its storage. Both found none.

- Hash join lanes and `thread_safe_queue` use the new forms.
- `HJOIN_EXCH_BUF` uses the aligned pool.
- Other types use `cub_aligned_alloc`, the global aligned `new`, static storage, or the TBB allocator.
- A `static_assert` in `placement_new` fired only for `bestspace::shard`, whose block comes from `cub_aligned_alloc`.

## Verification

All local runs used GCC 11.5.0 on Linux x86-64.

| Check | Result |
|---|---|
| New unit test on head, debug and release | Pass, 50 of 50 runs each |
| Same test with the base header, debug and release | Fails 95 of 130 assertions, so it detects the alignment defect |
| Same test without the new aligned `operator delete` forms | Fails, so it detects the leak for a scalar object |
| Same test without the array `operator delete` forms | Passes, see SYS-1 |
| Database run on a debug build, memory monitor off and on | The parallel hash join returned the expected 200,000 rows, with no crash or assertion |
| `cubrid-static-check` on the pinned commits | Nothing new from cppcheck, clang-tidy or duplicate detection. cppcheck could not fully parse `query_hash_join.c` at base or head |
| Changed translation units with release flags and `-Werror` | Pass |
| [CI run 52432528301](https://github.com/CUBRID/cubrid/actions/runs/52432528301) on the reviewed head | Debug and release builds, `test_sql`, `test_medium`, `test_shell` and `test_sql_by_cci` pass |

### Values seen in the running server

A debugger stopped the server right after the exchange created its pool. Each run promoted two queries to the exchange:

| Monitor | `pool_area % 64` | `pool % 64` | `work_q % 64`, `free_q % 64` | Pool inside the block |
|---|---|---|---|---|
| off | 48, 48 | 0, 0 | 0, 0 | yes |
| on | 48, 48 | 0, 0 | 0, 0 | yes |

- The raw block was not on a 64-byte boundary in any of the four cases, so the correction is needed.
- The first query failed with a `sum (int)` overflow, an error in the reviewer's query. It exercised the cleanup after an error, and the block was freed once.
- With the monitor on, `cubrid memmon` then showed 0 bytes for the hash join lines, including the two queues and the build lanes.

## Coverage

| Path | Reviewer | Result |
|---|---|---|
| `src/base/memory_wrapper.hpp` | Systems and concurrency (Opus) | Complete |
| `src/query/query_hash_join.c` | Query, storage performance and concurrency (Sonnet) | Complete |
| `unit_tests/memory_wrapper/*`, `unit_tests/CMakeLists.txt`, `unit_tests/AGENTS.md` | Systems (Opus) | Complete, SYS-1 and SYS-2 |
| Recovery and HA | Not applicable | The change touches no log record, page or replication data |

### Limits

- The full local release build stopped at `src/object/object_domain.c` with `-Werror=return-local-addr`, a GCC 11.5 diagnostic in a file that this PR does not change. The CI release build passed.
- The multi-lane build and spilled probe paths were checked by compiling and by reading, not in the database run.
- No SA, CS or Windows build was made locally, no ThreadSanitizer run, no injected allocation failure, and no performance measurement.

## Budget

Bounded mode with no hard cap: two reviewers and the coordinator. Reported reviewer usage was about 213,000 tokens (systems) and 244,000 tokens (query). Coordinator usage was not measured. No reviewer was restarted.
