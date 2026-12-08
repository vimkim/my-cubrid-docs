# Systems + Storage/performance review of PR #9033 (CBRD-28312)

<!-- Saved verbatim by the coordinator from the in-process subagent's final text (sonnet / xhigh). HTML entities decoded. -->

## 1. Pinned identity
- `git rev-parse HEAD` in `/home/vimkim/gh/cb/CBRD-28312-pr-9033` gave `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`, which is the pinned head.
- Merge base is `e228a2a9d0342c4c0c04950932300f467a1d3a5c`.
- `gh-pr-info` reports PR #9033, state OPEN, head branch `CBRD-28312`, base `develop`.
- `git status --short` was empty at the start and again at the end. I did not modify the checkout.
- Probe sources and outputs are in `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-2a3afdeaf9-a1/reviewer-systems-storage/evidence/` (`EV` below).
- Instruction sources read: root `AGENTS.md` and `src/AGENTS.md`; `/home/vimkim/my-cubrid/CUBRID.md` (no `AGENTS.user.md`); the reviewer contract.

## 2. Assigned and inspected paths
All inspected at head; where noted, also at the merge base.
- `src/storage/oos_small_vector.hpp`
- `src/storage/heap_pending_record.{hpp,cpp}`
- `src/base/mem_block.hpp`, plus `mem_block.cpp` at base and at `bc65b71677`
- `src/storage/record_descriptor.{hpp,cpp}`
- `src/storage/heap_file.c`: `heap_attrinfo_dbvalue_to_recdes`, `serialize_oos_value`, `prepare_oos_insert_requests`, `insert_to_oos`, `prepare_record`, `transform_to_disk_internal`, `determine_disk_layout`, and the `heap_recdes_get_oos_refs` templates
- `src/storage/heap_file.h`
- `src/storage/oos_file.cpp`: `oos_insert_record_in_fixed_page`, `oos_pack_reclaim_intent`, and the three `oos_log_*_intent` functions
- `src/storage/oos_file.hpp`, `oos_util.{cpp,hpp}`
- `src/storage/heap_oos.cpp`: `finalize_record`, `publish_reused_in_order`, `collect_dropped_refs`
- `src/thread/thread_entry.{hpp,cpp}`, `thread_entry_task.cpp`
- `src/transaction/locator_sr.c`: `locator_insert_force`, `locator_update_force`, `locator_attribute_info_force`, `locator_finalize_oos_record`, `xlocator_upgrade_instances_domain`, `redistribute_partition_data`
- `src/query/query_executor.c`: REPLACE and ON DUPLICATE KEY UPDATE paths
- `src/loaddb/load_server_loader.cpp`
- `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp` and its `CMakeLists.txt`

## 3. Invariants checked and safety facts
Evidence levels follow the contract (2 = source locations, 3 = path argument, 4 = executed probe).

| # | Safety fact | Established by | Level |
|---|---|---|---|
| F1 | At most one live `heap_pending_record` per `THREAD_ENTRY` holds the scratch lease. A nested one falls back to its own allocations. | `heap_pending_record.cpp` constructor: `if (thread_p != nullptr && !in_use)` then `in_use = true`. | 4 (probe C a, d, e) |
| F2 | `payload_buf` is realloc'd only by the lease holder, and only while `m_payload_used == 0`. | `reserve_payload_scratch`: `m_scratch_owner == nullptr \|\| m_payload_used != 0` returns early. | 4 (probe C b) |
| F3 | `record_buf` is never realloc'd (fixed at `IO_MAX_PAGE_SIZE`, 16384). If the record needs more, `record_descriptor::resize_buffer` switches to a separate own block. The scratch is untouched and the lease stays held. | `record_descriptor.cpp:151-168`; `set_external_buffer` does not put the buffer into `m_own_data`. | 4 (probe C f) |
| F4 | The scratch is freed only in `entry::clear_resources`, after `assert (!in_use)`. | `thread_entry.cpp:322-327`. | 2 |
| F5 | A move transfers the lease, and the moved-from object's destructor neither frees nor releases. | Move constructor nulls `other.m_scratch_owner`; `oos_small_vector` move clears the source. | 4 (probe C d) |
| F6 | The destructor frees only `heap_owned` payloads. `retain` is called only from `heap_file.c:16182`. | `heap_pending_record.cpp` destructor. | 4 (probe C b: 7 heap-owned buffers freed, 2 scratch views not freed, ASan/LSan clean) |
| F7 | `try_alloc_payload` is bounds-safe and 8-byte aligned. | Probe: offsets 0 and 104; exact fit allowed; overflow, size 0 and size over capacity return `nullptr`. | 4 |
| F8 | Estimate versus write cannot overrun. The write path compares the actual `length = get_disk_size_of_value(...)` against `recdes->area_size` (set from the estimate) and mallocs when larger. | `heap_file.c:15227-15235`. Covers the LOB branch that changes the value after estimation, and the domain-type vs value-type difference. | 3 |
| F9 | No double free in `serialize_oos_value` or the caller. | `heap_file.c:15281-15314` and `16182-16196`. | 3 |
| F10 | The `oos_insert_record_in_fixed_page` fast path produces the same record bytes as `oos_prepend_header`. | `oos_file.cpp:2580-2611` versus `2138-2160`. | 3 |
| F11 | `oos_small_vector` is correct and has the strong exception guarantee (temp + noexcept swap on spill). | Probe A2: 160 differential-fuzz configurations against `std::vector`, 0 mismatches, 42 injected `bad_alloc` caught with state unchanged, targeted spill failures, aliasing `push_back(v[i])`, moves from inline and heap states. ASan/LSan clean. UBSan runtime not installed. | 4 |
| F12 | Every element type used satisfies the trivially-copyable and trivially-destructible `static_assert`. | Probe A1 against the real headers. | 4 |
| F13 | All `.c` files with new C++ syntax are wrapped in `/* *INDENT-OFF/ON */`. | GNU indent 2.2.11 on head and base copies of `heap_file.c`, `heap_file.h`, `locator_sr.c`, `query_executor.c`: 0 diff lines each. astyle (CI flags) on 12 changed `.cpp`/`.hpp` files: 0 diff lines each. | 4 |

Probe A1 raw output (`EV/probe_traits.out.txt`):
```
heap_oos_column_plan   N=16 trivially_copyable=1 ... sizeof(T)=56 sizeof(vec)=936
RECDES N=8 ... sizeof(vec)=232 | oos_insert_request N=8 ... sizeof(vec)=296
oos_chain_ref N=8 ... 168 | pending_value N=8 ... 360 | oos_published_ref N=8 ... 232
retained_value N=4 ... 136 | char N=320 ... 360
sizeof(heap_pending_record)=240   IO_MAX_PAGE_SIZE=16384
```

Probe C (real `heap_pending_record.cpp`, `record_descriptor.cpp`, `mem_block.cpp`, SA_MODE, ASan; `EV/probe_pending.out.txt`):
```
payload_cap after reserve(50000) = 65536
payload_cap after reserve(500000) = 65536
resize beyond external buffer: data moved off scratch (own block), lease held=1
probe_pending: bad=0
exit=0
```

Probe A2 final lines (`EV/probe_small_vector.out.txt`, exit 0):
```
targeted push_back spill failure: threw=1 size=4 data[3].a=3
targeted resize spill failure: threw=1 size=4
targeted reserve spill failure: threw=1 size=4
alias push_back ok size=206 | move heap: b.size=0 c.size=11 | moved-from reuse ok
TOTAL bad=0
```

## 4. Commands run (exit status)

| What | Result |
|---|---|
| `g++ -std=c++17 ... probe_traits.cpp` (real headers, ASan), then `./probe_traits` | build 0, run 0 |
| `probe_small_vector` (ASan, `detect_leaks=1`) | build 0, run 0 |
| `probe_ss1_leak_pattern` | `post` mode exit 1 (LSan leak), `pre` mode exit 0 |
| `probe_pending` (real `.cpp` files, SA_MODE, ASan) | build 0, link 0, run 0 |
| Release-like compile (`-O2 -DNDEBUG -Wall -Wextra -Werror`, SERVER_MODE flags) of 9 changed TUs | all 0 (`EV/release_tu_check*.out.txt`) |
| `sizeof(heap_pending_record)` at base vs head | base 112, head 240 (`EV/probe_sizeof_base.out.txt`) |
| Python fnmatch of the four new test names against the `string(CONCAT ...)` filters | no match for any of the four (`EV/new_tests_filter_match.txt`) |

No engine build, cmake, just, ctest or server. Coordinator build logs fail only on `test_oos_vacuum_server.cpp` and `test_oos_real_vacuum_server.cpp` (`heap_alloc_new_pages` arity); at the merge base `heap_file.h:886-887` already declares 6 parameters, so pre-existing.

## 5. Candidate findings

**SS-1 (proposed P3): leak of the in-flight OOS payload when a vector spill throws, on the legacy no-pending path**
- Location: `src/storage/heap_file.c:15348-15349` (`payloads->push_back (payload)`, `requests->push_back (request)`); error handling `15403-15418`, cleanup `15430`.
- Introduced by the PR: removed `payloads.reserve (attr_info->num_values)` / `requests.reserve (...)` that ran before any payload malloc.
- Preconditions: `pending == nullptr` and `!keep_form` (server caller `locator_allocate_copy_area_by_attr_info`, `locator_sr.c:9954/9958`, via `heap_attrinfo_transform_to_disk[_except_lob]`); 9+ OOS-selected columns; spill allocation fails.
- Violated invariant: allocation ownership on partial failure. The just-serialized `payload.data` is not yet in `payloads`; `cleanup` frees only entries in `payloads`.
- Reproduction: `EV/probe_ss1_leak_pattern.cpp` (pattern probe with the real `oos_small_vector.hpp`, not the production function):
  ```
  mode=post (no upfront reserve): LeakSanitizer: 64 byte(s) leaked in 1 object(s)   exit=1
  mode=pre  (reserve upfront):    threw=1 payloads_held=0, no leak                  exit=0
  ```
- Impact: OOM-only, one buffer per failure. Fix: push before anything can throw, reserve up front, or free the in-flight payload on the exception path.
- Evidence level: 4 for the container pattern, 3 for production reachability.

**SS-2 (proposed P3, performance, code-based, not measured): CPU and memory side effects**
- Extra `pr_data_writeval_disk_size` calls (`heap_file.c:16152-16178`): two per OOS-selected column on the scratch path, four in total with `determine_disk_layout` and `dbvalue_to_recdes`. Strings cache the compressed size; JSON (`mr_data_lengthval_json` → `db_json_serialize_length`, `db_json.cpp:4017`) re-traverses the document each time. Fix: reuse `column_size[]` from `determine_disk_layout` or keep the estimate in the plan.
- Per-thread retained memory: `record_buf` 16 KiB on first DML; `payload_buf` 8→64 KiB, never shrinks; both until `entry::clear_resources`. Upper bound model ~8 MB at 100 clients, ~320 MB at 4000. Not measured.
- Large OOS values (>64 KiB or beyond remaining scratch) still use per-value `malloc`.
- `sizeof(heap_pending_record)` 112 → 240 bytes (measured); loaddb counts `capacity () * sizeof (heap_pending_record)` toward its 8 MiB retained limit (`load_server_loader.cpp:954`), so small-row batches flush ~40% sooner (inference). Loaddb uses the default constructor.
- Stack: `oos_plan` 936 B, `payloads`+`requests` 528 B, `oos_candidates` 232 B, `oos_insert_record_in_fixed_page` 16 KiB frame — all at or near leaves; no recursion growth found.
- Evidence level: 2–3 for the model, 4 for sizeof.

**SS-3 (proposed P2, test coverage): the four new scratch tests are not run by ctest, and two fail when run directly**
- Registration: only filter-based `add_test`s for `test_oos_sql_deferred_write`; none of `ScratchReuseAndCleanupAcrossOutcomes`, `NestedPendingRecordsStayIndependent`, `ForeignKeyCascadeWithOosCleansScratch`, `SpilloverMixedOwnershipAndWideColumns` matches any pattern (`EV/new_tests_filter_match.txt`). No filter-coverage guard.
- Failures (coordinator logs): `ScratchReuse...` fails alone at `:2257` (`payload_buf` NULL) and `:2287` (`heap_oos_finalize_record` returns 0); `NestedPending...` passes alone but fails in a combined run with `-2`.
- Cause (source-based): `std::string (6000, 'x')` in a `VARCHAR` is compressed (`mr_lengthval_string_internal` returns compressed size), stays inline, so no payload scratch and the armed fault is never consumed (`heap_oos.cpp:942`); the armed one-shot leaks into the next test.
- Fix: incompressible content (BIT VARYING) or `enable_string_compression=no`; disarm the fault; add tests to a ctest filter.
- Evidence level: 4 for the filter mismatch, 4 for the failures (coordinator logs), 2 for the cause.

## 6. Cleared risks and rejected hypotheses
- Scratch overwrite or realloc while a view is live: rejected (F1–F3; probes C(a), C(b), C(f) clean under ASan).
- Double free or invalid free of scratch pointers: rejected (F6, F9).
- Wrong RECDES initializer order: rejected (`area_size, length, type, data`, `storage_common.h:222-229`).
- Allocator pairing: rejected (`cub_alloc`/`cub_free` in SERVER_MODE; libc in SA_MODE; `memory_wrapper.hpp` still last).
- `extensible_block` null guards: no behavior change (every dealloc tolerates NULL; `freemem` still sets `dim = 0`).
- CBRD-28399 interaction (base `bc65b71677`, `5d89ad57b5`): no behavior change in my paths; `standard_alloc` throws `bad_block_alloc` before modifying the block; `heap_attrinfo_prepare_record` catches it; `retain` catches `std::bad_alloc`. Merged tree not built.
- Record content lost on resize beyond 16 K: rejected (S_DOESNT_FIT loop rebuilds).
- Stale bytes in a reused buffer: rejected as a regression.
- `heap_oos_publish_reused_in_order` early branch: equivalent on all valid inputs.
- GNU indent and astyle policy: satisfied (F13).
- Release `-Werror` / `-Wmaybe-uninitialized` on the inline buffer: none in the nine TUs.
- `std::optional` emplace/reset in `locator_sr.c`: safe (probe C(e)).
- `std::launder` on an empty inline buffer: harmless on GCC.

## 7. Independent answer to the shared question
No, not under the invariants the code establishes, but those invariants rest on caller scoping rather than an enforcement mechanism. Lease exclusivity (F1); payload buffer realloc'd only before any hand-out (F2); record buffer never moves (F3); freed only at entry destruction (F4); moves carry the lease (F5); re-emplace releases first. Every RECDES / `oos_buffer` view found is function-scoped within the pending owner. Caveats: (1) a future caller storing a view beyond the owner would read stale-but-valid memory that ASan can no longer flag (detectability regression, not a present bug); (2) level 4 for the primitives, level 3 for call-site scoping; no engine-level ASan run over nested DML.

## 8. Unresolved questions
- Whether the author ran the four new tests with a non-default config (SS-3).
- OOM injection at the production spill (SS-1) and engine-level ASan over nested-DML paths not run.
- Release-preset `-Werror` approximated with single-TU compiles.
- UBSan not run.

## 9. Coverage status and budget
- Coverage: complete for the assigned paths and invariants, with the limits above.
- Budget: about one focused pass. Nothing left running.
