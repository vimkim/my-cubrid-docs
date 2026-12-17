# Findings: group A-bestspace

Repo HEAD ee957d8b63 (develop). Files: src/storage/bestspace.cpp, bestspace.hpp, bestspace_map.cpp, bestspace_map.hpp.
Read-only audit. Line numbers are from HEAD.

The component is written exception-averse on purpose. The comments at bestspace.cpp:2032-2033 and
bestspace_map.cpp:53-54 say "the engine does not use exceptions": the code allocates with malloc and placement_new
and checks for NULL. Two places break that rule: the `std::deque<shard>` member and one plain `new` in the TLS cache.

## A. Per-file counts table

| file | lines | STL-alloc sites | new (noexcept-macro / throwing) | .at/sto*/regex | throw | try/catch | noexcept | R1 | R2 | R3 | R4 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| bestspace.cpp | 2649 | 2 (deque default ctor 1452, deque emplace_back 1487) | 1 / 1-in-SA (2455 `new registry_entry`: noexcept macro in SERVER non-ASan, throwing in SA_MODE/ASan); placement_new 1 (2061, ctor throws via deque) | 0 | 0 | 0 | 5 (definitions 86,131,166,235,278) | 2 | 0 | 0 | 1 |
| bestspace.hpp | 667 | 0 (declares `std::deque<shard> m_shards` 459; the sites are counted in the .cpp) | 0 | 0 | 0 | 0 | 9 (atomic_wrapper load/store/exchange/cas 140-155; ctor decls 164,181,202,227,248) | 0 | 0 | 0 | 0 |
| bestspace_map.cpp | 2522 | 0 | 0 (bsmap_alloc 56-71 = malloc + placement_new; the ctors cannot throw) | 0 | 0 | 0 | 0 | 0 | 0 | 0 | (in A-3) |
| bestspace_map.hpp | 472 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |

std::mutex lock sites (std::system_error, rolled into finding A-3): bestspace.cpp has 22 lock_guard + 5 unique_lock + 1
`unique_lock::unlock` (2448). bestspace_map.cpp has 18 lock_guard.

## B. Findings

| id | file:line(s) | function | construct | exception | context held | escape path / current handling | risk | recommended fix |
|---|---|---|---|---|---|---|---|---|
| A-1 | bestspace.cpp:1452, 1487 (reached from 2061); bestspace.hpp:459 | `bestspace::bestspace` ctor, via `bestspace_registry::create` (placement_new at 2061) | `std::deque<shard> m_shards`. The default ctor allocates the deque map and the first node. Each `emplace_back(*this)` allocates one 4800-byte node, aligned to 64, through `::operator new(size, align_val_t(64))` (`__deque_buf_size(4800)`=1). With the default shard count of 8 that is 8+ allocations, plus a map reallocation. | std::bad_alloc, in ALL build modes. The `new` macro does not apply to std::allocator. memory_wrapper.cpp:130 replaces the aligned `operator new`, and it throws. | Only caller is `heap_build_bestspace` (heap_file.c:5051). It runs with the heap header page WRITE latched (`header_watcher`): either the caller's watcher (heap_file.c:11056, heap stats sync) or the watcher fixed in `heap_find_bestspace` (5136-5146). The paths come from `heap_find_bestpage` (5170) for insert (`heap_get_insert_location_with_lock` 30023, `heap_find_location_and_insert_rec_newhome` 30222). They also come from the update/delete newhome paths (`heap_update_home` 32552 and `heap_update_relocation` 32122, which already hold the home/forward page and the header (`heap_fix_header_page`); `heap_delete_relocation` 31010, `heap_delete_home` 31480, `heap_update_bigone` 31863). The object lock is held. | No try/catch anywhere in the call chain: none in the bestspace files, and none in heap_file.c on this path (its try blocks are only in the OOS/attrinfo/chkoos code). The partly built bestspace runs member dtors only, not `~bestspace`. So the `map` and `map_pages` it was handed leak, the malloc'd `node` and `area` leak (2035-2036), and the header page latch (plus the home/forward latches on the update paths) is never unfixed. The process then terminates or hangs on the latch. The `create()` nullptr contract (heap_file.c:5054 → ER_OUT_OF_VIRTUAL_MEMORY) is bypassed. | R1-critical | Minimal fix: in `create()`, put `try { placement_new(...) } catch (const std::bad_alloc &) { bestspace_map::destroy(map); free map_pages, area, node; return nullptr; }`. The caller already turns nullptr into ER_OUT_OF_VIRTUAL_MEMORY, and m_mutex is not held yet. Better fix: replace `std::deque<shard>` with a malloc/posix_memalign array of `shard_count` shards built with placement_new (shard ctor is noexcept). That matches the file's own no-exception design, and the shard count is fixed at construction. |
| A-2 | bestspace.cpp:2455 (and 2462-2463) | `bestspace_registry::find_from_global`, reached from the public `bestspace_registry::find` | `cache = new registry_entry;` (TLS LRU cache node) | SA_MODE / ASan / non-macro builds: std::bad_alloc. SERVER_MODE non-ASan: the noexcept macro `new` returns NULL. `assert(cache != nullptr)` is compiled out in release, so `cache->hfid = *hfid` at 2463 dereferences NULL (SIGSEGV, not an exception, but the same OOM path). | `bestspaces.find` callers in heap_file.c: `heap_find_bestspace` 5135 (header page WRITE latched). `heap_bsmap_feedback` 5967 and 6017 (the caller holds the changed heap page latched; the contract at 6047-6048 is "before it releases the page latch"). These run from DML, from vacuum (vacuum.c:1970, 2495, 2691, 2720, 2769, 2800, 3034), and from the rollback/undo hook (`heap_bestspace_rollback_feedback`, log_manager.c:8158). `heap_bsmap_still_unloaded` 5345 runs under the `bestspace_pending` stripe std::mutex (released by RAII on unwind) with the page latch held. `heap_bsmap_drop_removed_page` 6110 is reached from `heap_remove_page_on_vacuum` 4702, inside `log_sysop_start` 4570 .. `log_sysop_commit` 4717 with the header, prev, next and page WRITE latched; also from `heap_vpid_remove` 4386. | No try/catch. registry m_mutex was already unlocked (2448), so the registry stays consistent. On a throw, the page latches, the vacuum sysop, or the undo in progress are left behind. | R1-critical (SA_MODE: exception; SERVER_MODE: NULL deref) | The cache is only an optimization. Use `malloc(sizeof(registry_entry))` and on NULL return `entry` without caching (and fix `~registry_cache` 1996 to `free`). Or use `new (std::nothrow)` written so the macro does not apply. Either way the lookup cannot fail. |
| A-3 | bestspace.cpp: 1572, 1595, 1627, 1634, 1647, 1654, 1677, 1684 (`m_layout_mutex`); 2016, 2064, 2097, 2112, 2143, 2170, 2205, 2221, 2238, 2248, 2256, 2281, 2299, 2315, 2330, 2379, 2400, 2437 (`m_mutex`), unlock 2448. bestspace_map.cpp: 402, 699, 737 (`m_grow_mutex`); 2057, 2067, 2086, 2197, 2237, 2287, 2368, 2387, 2411 (stripe mutex); 2256, 2421, 2446, 2469, 2488, 2509 (`m_lost_mutex`) | many: `bestspace::map_*`/orphan helpers, `bestspace_registry::*`, `bestspace_map::reserve/grow`, `bestspace_sector_table::*`, `~bestspace_registry` (2016) | `std::lock_guard/unique_lock<std::mutex>` → `std::mutex::lock`; `unique_lock::unlock` | std::system_error (EINVAL/EDEADLK/EPERM). Only possible on a broken invariant; a default pthread mutex used correctly never fails. | Several sites run under page latches: m_layout_mutex is "taken after page latches" (bestspace.hpp:417); the stripe mutex in feedback runs under the page latch; m_grow_mutex in `reserve()` runs during shard allocate. One site is in a destructor (2016, static `~bestspace_registry` at shutdown), where a throw means terminate. | Not caught. RAII guards unlock on unwind, but outer C frames would leak their latches. | R4-logic | No change needed. Document that std::mutex is assumed not to throw. |

R2 / R3: none. Every C-callable entry in these files either cannot throw (apart from A-3) or is covered by A-1/A-2. The
nullptr/bool/int contracts are kept except in those two places.

### C-callable entry points used from outside (and their throw status)

The callers are all in heap_file.c, plus vacuum.c:7361 `bestspaces.destroy`.

- `bestspaces.create` (5051): throws, A-1.
- `bestspaces.find` (5092, 5135, 5345, 5967, 6017, 6110): throws in SA / NULL deref in SERVER, A-2.
- `bestspace::find` (5179, via `heap_find_bestpage`; shard find/allocate, `pgbuf_ordered_callback` + `wait_for_shard_allocation`): no throw-capable op apart from A-3. The `std::this_thread::yield/sleep_for` calls do not throw in practice.
- `bestspaces.destroy` (6233, vacuum.c:7361), `quiesce`/`end_quiesce` (22586/22599), `pin`/`pin_all`/`unpin*`, `begin_work`/`end_work`/`may_work`/`is_dropped`, `create_count`/`destroy_count`, `for_each`, `empty`: mutex + condition_variable only (A-3). libstdc++ 11 `condition_variable::wait(unique_lock&)` is declared noexcept, and the predicate lambdas do not throw.
- `bestspace_map::*` (`create`, `load_sector`, `feedback`, `feedback_if_known`, `release`, `reserve`, `claim*`, `forget`) and `bestspace_sector_table::*` (`record`, `record_if`, `update_if_present`, `record_sector`, `restore_sector`, `take_group`, `take_all`, `list_groups`, `mark_lost`, ...): malloc/realloc with NULL checks (NO_MEMORY / false / lost marks). They call no STL allocation. The `record_if`/`update_if_present` callback (`heap_bsmap_still_unloaded`) is the only path into A-2 from under a stripe lock.
- `bestspace_recovery.*` (heap_bestspace_rv_record / rv_finish, restart recovery): malloc-based, no throw, except A-3.

## C. Existing try/catch / noexcept inventory

- try/catch: none in the 4 files.
- noexcept (14 in total, all trivially safe):
  - bestspace.hpp:140, 145, 150, 155: `atomic_wrapper::load/store/exchange/compare_exchange_strong` (std::atomic ops on lock-free types; static_asserts at 513-515).
  - bestspace.hpp:164/181/202/227/248, with definitions in bestspace.cpp:86, 131, 166, 235, 278: ctors of `bitmap`, `L1`, `L2`, `L3`, and `shard(bestspace&)`. They only initialize atomics and PODs.
- Implicit-noexcept destructors:
  - `~bestspace` (1491): `bestspace_map::destroy` + free.
  - `~registry_cache` (1989, thread_local): `delete`.
  - `~bestspace_registry` (2012): lock_guard, see A-3.
  - `bsmap_free`: explicit dtor + free.
  - None of them allocates.

## D. Patterns & notable observations

- The component is a deliberate "no-exception C++ island". It uses `malloc` + `placement_new` (`bsmap_alloc`, bestspace_map.cpp:56-71; `bestspace_registry::create`, bestspace.cpp:2035-2061), fixed `std::array`s, atomics, and NULL/bool/enum results. Its OOM paths are well formed (lost marks, nullptr → ER_OUT_OF_VIRTUAL_MEMORY at heap_file.c:5054).
- The two defects are where an STL or `new` allocation got past that design. The `std::deque<shard>` member allocates through std::allocator. The memory_wrapper `new` macro never reaches std::allocator, so it throws in SERVER_MODE too, even though the comment at 2032 says the design avoids exactly that. The one plain `new registry_entry` (2455) has no NULL check.
- A-1 has one entry boundary, `bestspace_registry::create()`. A single `catch (std::bad_alloc&)` there, freeing map/pages/node/area and returning nullptr, fully contains it. No latch, mutex or sysop is touched inside create() before the ctor runs (m_mutex is taken after placement_new).
- The cleaner A-1 fix is preallocation: `shard_count` is known up front and `shard` has a noexcept ctor. A malloc'd array with 64-byte alignment (posix_memalign or `cub_aligned_alloc`) plus placement_new removes the exception source entirely.
- A-2 needs no error path: the TLS cache is optional. On allocation failure, skip caching and return the entry found in the global list.
- A-2 differs by mode. SA_MODE (createdb, loaddb -S, standalone vacuum) throws bad_alloc through rollback, vacuum sysops and page latches. SERVER_MODE gets a NULL deref instead, because `assert(cache != nullptr)` is compiled out in release.
- heap_file.c has no try/catch around any bestspace call. Its try blocks (15644, 16146, 16211, 16268, 19829, 19976, 20035, 37264) are all in the OOS/attrinfo/chkoos code.
- The contexts that matter here are heap header WRITE latch (create, find), heap data page latch (all feedback), vacuum sysops (`heap_remove_page_on_vacuum`), and rollback undo (`heap_bestspace_rollback_feedback`). An exception from bestspace would be R1 almost anywhere, so the fixes belong inside bestspace.cpp, not in callers.
- `bestspace::find` (the per-insert hot path) contains no throw-capable allocation. Its only waits are `pgbuf_ordered_callback` + yield/sleep, which do not throw.

## E. Machine-readable footer

```json
{"group": "A-bestspace", "files": 4, "findings": {"R1": 2, "R2": 0, "R3": 0, "R4": 1}, "try_catch": 0, "noexcept": 14}
```
