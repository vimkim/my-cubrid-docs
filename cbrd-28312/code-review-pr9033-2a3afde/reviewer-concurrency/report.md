# Concurrency / lifetime review: PR #9033 (CBRD-28312)

<!-- Saved verbatim by the coordinator from the in-process subagent's final text (opus / xhigh). HTML entities decoded. -->

**Verdict:** I found no P0–P2 defect in my assigned scope. I did not run the engine. The lease mechanism was checked by a probe linked against the production code (evidence level 4). The call-chain arguments are source-level (level 3).

### Pinned identity
- Checkout `/home/vimkim/gh/cb/CBRD-28312-pr-9033`: `git rev-parse HEAD` returned `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`, matching the pinned head. Merge base is `e228a2a9d0`. The tree was clean.
- `gh-pr-info` reports PR #9033, state OPEN, `headRefName=CBRD-28312`, `baseRefName=develop`, and a `headRefOid` that matches HEAD.

### Paths inspected
- **Lease code:** `src/storage/heap_pending_record.{hpp,cpp}`.
- **Thread entry lifecycle:** `src/thread/thread_entry.{hpp,cpp}` (`clear_resources` is called only from `~entry`, line 239); `src/thread/thread_entry_task.cpp` (`retire_context` / `recycle_context`); `thread_manager.cpp`: entry claim/retire, and how SA_MODE runs tasks inline.
- **Changed hunks in `src/transaction/locator_sr.c`:** `locator_insert_force` (6950), `locator_update_force` (7975), `locator_attribute_info_force` (10177 fallthrough, 10183 emplace), `xlocator_upgrade_instances_domain` (15067), `redistribute_partition_data` (15607).
- **Changed hunks in `src/query/query_executor.c`:** REPLACE (21799) and ON DUPLICATE KEY UPDATE (22030).
- **Callers and consumers:** `locator_finalize_oos_record`, `locator_move_record`, `heap_oos_finalize_record`; `heap_oos_value_ref::decode_stub`, the only caller of `resolve`/`owns`; `heap_attrinfo_transform_to_disk_internal` (16167/16176); `heap_attrvalue_read` (inline values point directly into the record buffer at 12875; OOS values are copied); partition pruning, FK cascades (`locator_check_primary_key_delete`/`_update`: 6313, 6701, 11396); `xlocator_force`, `xlocator_repl_force`, `locator_force_for_multi_update`, the loaddb pending vector.
- **Threading paths:** parallel-query workers (`m_px_orig_thread_entry` users, `px_scan_checker`, `pl_execution_stack_context`); the eager-receive loop (`server_support.c:2271/2394`); SA loader `longjmp` sites.

### Invariants checked
- **I1:** At most one live lease per thread entry. Only the lease holder reads or writes `record_buf`/`payload_buf`, and only the destructor releases the lease.
- **I2:** `payload_buf` is reallocated only when the current lease has handed out no payload pointers.
- **I3:** No record or value pointing into scratch is read after its lease ends.
- **I4:** A thread entry's scratch is used by only one OS thread at a time.
- **I5:** No exit path leaves `in_use` set.

### Safety facts
- **F1 (I1):** The constructor leases only when `!in_use` (`heap_pending_record.cpp` 51–68); otherwise it uses its own heap buffers. The destructor releases only when `m_scratch_owner` is set (105). The move constructor clears the source's owner (86). Move assignment does not exist. Every lease holder in production is a stack local or a function-scope `std::optional` emplaced once and never reset. No leased pending is moved into a container; loaddb's `std::vector<heap_pending_record>` holds default-constructed records, which never lease.
- **F2 (I2):** `reserve_payload_scratch` returns early when `m_payload_used != 0` (113). Payload pointers come only from `try_alloc_payload`, which always increases `m_payload_used`. `reserve` is called once per prepare (16167), before any allocation. `prepare` runs once per pending (assert at heap_file.c 15447).
- **F3 (I3, nesting):** Every nested DML that could run while a lease is held sees `in_use==true` and falls back to its own heap buffers: FK `ON DELETE CASCADE/SET NULL` (6313) and `ON UPDATE SET NULL` (6701 via 11396; `ON UPDATE CASCADE` is unimplemented and asserts); REPLACE duplicate delete (21946); partition row move (in `locator_update_force`, `received` has not been emplaced when the move branch returns at 7960); copy-area `received` (6950/7975) and the copy-area paths in `xlocator_force` (9756/9782). Cascades read the outer record (`upd_recdes` at 6650, the new key via 11396) while the outer lease is still held.
- **F4 (I3, escapes):** Every `RECDES` copy of a leased record goes out of scope with its owner: `new_recdes` (10037/10190), `converted` (6849/7396), `local_record` (15617), the REPLACE/ODKU `new_recdes`/`recdes`. Scratch payload pointers are consumed inside `heap_oos_finalize_record` or copied out by `heap_oos_value_ref::read_into`. The replication key is packed immediately (`replication.c:536–556`). The partition-pruning attribute info is cleared at its cleanup step.
- **F5 (I4):** Parallel-query workers run on their own pooled entries (`px_query_task.cpp:126–134`, `query_executor.c:8347`). DML procs are never handed to workers (`px_scan_checker.cpp:1040–1056`, `px_scan.cpp:904`). Entry handoff goes through the manager's mutex-protected pool. `clear_resources` runs only in `~entry`. Stored-procedure SQL arrives as separate requests, and the eager-receive loop runs only after the previous request has fully returned (2271).
- **F6 (I5):** Every `goto` in a lease scope leaves the scope, so destructors run. The constructor cannot throw after it sets `in_use`. The only server-reachable `longjmp`s are in SA loaddb, called from loader-level code, never across locator frames (`load_sa_loader.cpp:4986/7090`).
- **F7:** malloc, realloc and free all go through the same `memory_cwrapper` macros in both translation units.

### Decisive commands
Working directory: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-9033-2a3afdeaf9-a1/reviewer-concurrency/evidence/`
- `bash build_probe.sh`: exit 0. Recompiles production `heap_pending_record.cpp`, `record_descriptor.cpp` and `mem_block.cpp` with the server-debug flags from `build_preset_debug_gcc/compile_commands.json`, plus link stubs (`stubs.cpp`).
- `./probe_lease`: exit 0, `PASS (0 failures)` (raw output `probe_lease.out`): outer pending leases a 16384-byte `record_buf`; nested pending falls back (`data==nullptr`, no payload allocation, shared buffers untouched); inner destructor keeps `in_use`; outer destructor clears it. Inside one lease, `reserve(64K)` after an allocation does not move `payload_buf`, earlier payload bytes stay intact. Move transfers the lease and payload cursor (`pay2 == pay + 32`); destroying the moved-from object does not release. Disengaged optional and `nullptr` entry never lease. Informational: the next lease's `owns()` accepts a `RECDES` from the previous, destroyed lease; `resolve()` still returns null there.
- Limit: the probe's `cubthread::entry` is zeroed raw storage with the real layout; `clear_resources` and engine call chains are not exercised.

### Candidate findings
None at P0–P2.
- **CC-N1 (P3, introduced by this change; mechanism confirmed by the probe):** `owns()` (`heap_pending_record.cpp:200`) now identifies a record per thread, not per owner. The comment in `heap_oos_value_ref.cpp:76` says "require this allocation's prepared owner". A stale `RECDES` from a released lease now passes `owns()` against the next lease. No caller pairs a stale record with a newer pending. Suggested fix: per-lease generation number, or compare the record pointer and a lease id.
- **CC-N2 (P3, observability):** The REPLACE/ODKU index attribute info points into `record_buf` after those functions return (`query_executor.c:21838`, `22075`). The base had the same stale pointers into freed memory; nothing reads them before the next clear. A future stale read would now return overwritten bytes silently and ASan would no longer flag it.

### Shared question: can scratch be overwritten, reallocated or freed while a view still references it?
No reachable path in the pinned code. Realloc only by the lease holder before it hands out any pointer (F2, probe). Nested pendings cannot touch scratch (F3). Moves carry buffers and lease together (probe). `std::optional` emplaced once, never reset. `clear_resources` only in `~entry`. `RECDES` copies die with their owner (F4). Residual risk: stale views never read (CC-N2), weakened `owns()` check (CC-N1).

### Cleared or rejected hypotheses
- Lease reached from parallel-query workers, or two OS threads sharing one entry: rejected (F5).
- `longjmp` or exception leaving `in_use` set: rejected (F6).
- Debug assert in `recycle_context` firing in eager-receive or SA_MODE inline tasks: rejected.
- Dereferencing `&*pending` before emplace across the UPDATE→INSERT fallthrough: rejected (emplace at 10183 precedes every dereference; DELETE/default never touch `pending`).
- Source and target aliasing `record_buf` in `heap_prepare_oos_record`: rejected.
- `oos_small_vector` move causing a double free: rejected.

### Observations for other reviewers
- Performance: in `xlocator_force` paths, `received` takes the lease and allocates 16 KiB on first use per entry even when no OOS preparation is needed; nested cascades there then fall back. Performance only.
- HA: nested cascades call `heap_oos_begin_insert_publication`, which resets `thread_p->oos_oids`. Pre-existing, unrelated to the scratch buffers.

### Unresolved questions
None blocking. A guard against storing leased pendings in long-lived containers would protect I1 if that code changes later.

**Coverage:** complete for the assigned paths. **Budget:** one focused pass, within target.
