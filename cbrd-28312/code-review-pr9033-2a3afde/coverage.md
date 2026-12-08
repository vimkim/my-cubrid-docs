# Coverage: CUBRID/cubrid#9033 at `2a3afdeaf9` (attempt 1)

Comparison: `e228a2a9d0342c4c0c04950932300f467a1d3a5c..2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`. Seats and models:

- **SS** = systems + storage/performance (sonnet, xhigh)
- **CC** = concurrency/lifetime (opus, xhigh)
- **RH** = recovery + HA (sonnet, xhigh)
- **CO** = coordinator

## Per path

| Path | Primary | Also | Invariant | Evidence | Result | Remaining action |
|---|---|---|---|---|---|---|
| `src/base/mem_block.hpp` | SS | RH | Null-guarded dealloc keeps semantics | Every dealloc tolerates NULL; CBRD-28399 overlap reasoned | Clean | Merged tree not built (optional) |
| `src/storage/oos_small_vector.hpp` (new) | SS | RH | Container equals `std::vector` semantics; strong exception guarantee; trivially-copyable types | Probes A1/A2 (SS) and D (RH), ASan | Clean | — |
| `src/storage/heap_pending_record.{hpp,cpp}` | SS | CC | Lease exclusivity, realloc only before hand-out, move transfer, `heap_owned` frees | Production-linked probes (SS probe C, CC probe_lease) | Clean; M1 (`owns()` per thread) | — |
| `src/thread/thread_entry{.hpp,.cpp}`, `thread_entry_task.cpp` | CC | SS | Free only at `~entry`; `!in_use` at retire/recycle; one OS thread per entry | Source (F5/F6) | Clean | — |
| `src/storage/heap_file.c` (transform, serialize, insert_to_oos, prepare_record) | SS | RH | Estimate cannot overrun; no double free; ownership on partial failure | Source and pattern probe | **F2 (P3)** leak on spill out-of-memory | Fix F2 |
| `src/storage/heap_file.c` (`heap_recdes_get_oos_refs_impl`), `heap_file.h` | RH | SS | Identical body and error behavior | Source diff | Clean | — |
| `src/storage/heap_oos.cpp` | RH | SS | HA `oos_oids` order; no realloc after request pointers; dropped refs | Probe B (exhaustive model); source | Clean | — |
| `src/storage/oos_file.{cpp,hpp}` | RH | SS | Postpone payload bytes; OOS record bytes; no stack escape | Probe A (model); source | Clean | — |
| `src/storage/oos_util.{cpp,hpp}` | RH | — | Same membership semantics | Source | Clean | — |
| `src/transaction/locator_sr.c` | CC | SS, RH | Optional emplace before deref; nested-DML fallback; copy-area `received` | Source call chains; SS probe C(e) | Clean | — |
| `src/query/query_executor.c` | CC | SS | REPLACE/ODKU lease scope | Source | Clean; M2 (detectability) | — |
| `unit_tests/oos/sql/test_oos_sql_deferred_write.cpp` | CO | SS | New tests run and pass | ctest registration, direct runs, incompressible probe | **F1 (P2)** | Fix F1 |
| `unit_tests/oos/test_oos_reference_errors.cpp` | CO | — | Test registered and passes | `ctest` 7/7 | Pass | — |
| `unit_tests/oos/sql/CMakeLists.txt` (unchanged, governs F1) | CO | SS | Every new test has a filter | Script + ctest JSON | **F1** | Fix F1 |

## Cross-domain boundaries

| Boundary | Owners | Result |
|---|---|---|
| Scratch lifetime vs nested DML (FK cascade, REPLACE, ODKU, partition move, copy-area) | CC (primary), SS | Clean (level 3–4) |
| **Shared question:** can scratch be overwritten, realloc'd or freed under a live view? | SS (sonnet) and CC (opus), independently | Both: no reachable path |
| Container swap vs WAL payload bytes | RH, SS | Identical bytes (probe A) |
| `oos_oids` publication vs HA replica fixup | RH | Identical order (probe B) |
| OOS stack fast path vs redo log record | RH, SS | Identical bytes; log uses `length` |

## Not-applicable domains

None. Vacuum, slot reuse and recovery index code are untouched (RH S5.1/S5.2), so the formal vacuum-slot-undo model was not needed.

## Coverage limits

- No engine-level ASan run over nested-DML SQL scenarios.
- No HA end-to-end run.
- The merged tree with CBRD-28399 was not built.
- No release-preset build; per-TU `-O2 -DNDEBUG -Werror` compiles only.
- UBSan not run (runtime missing).
- Shell/SQL regression CI was pending at the snapshot.
