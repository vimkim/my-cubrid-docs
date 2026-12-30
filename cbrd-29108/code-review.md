# CUBRID/cubrid#9533 code review (CBRD-29108)

Goal: decide whether constructing and destroying the C++ objects that come from `malloc ()` keeps the behaviour of the engine, above all when recovery grows the transaction lock table.

**Result:** no confirmed defect. The lock table was grown in a running server while 12 slots held row locks of prepared 2PC transactions. The locks, the later commits and rollbacks, the shutdown and `checkdb` were all correct.

## Snapshot

| Item | Value |
|---|---|
| PR | https://github.com/CUBRID/cubrid/pull/9533 (author YeunjunLee) |
| Base (develop) | `429bbcdc595930d94bf61b7fc33eb8c0d276365b` |
| Merge base | `746253cf29ce9867247c8796c132b577c72db087` |
| Head | `67389f52d4b4794fce8d1e5e300b2115958cfc04` |
| Comparison | `git diff 746253cf29ce9867247c8796c132b577c72db087 67389f52d4b4794fce8d1e5e300b2115958cfc04`: 15 files, +138/-63 |
| Patch SHA-256 | `81a1693416d26abd46a368fb701a2188f79ff8248e3251e204f2b7bf9b6f3dff` |
| Specification | [CBRD-29108](https://jira.cubrid.org/browse/CBRD-29108), seven patterns |
| Date | 2026-12-30 (Asia/Seoul) |

## Verdict

- **Verdict:** `no-confirmed-findings`. Blocking count 0 (P0 0, P1 0, P2 0, P3 0).
- **Follow-up review required:** no. No material risk is open.
- This result covers the inspected scope only. It does not cover CI or merge readiness.

## Lock table growth

`lock_expand_tran_lock_slots ()` is the only place where the PR changes how live state moves. The author's listed workload restarts with the same settings, and that is unlikely to grow the table. This review forced the growth on a debug build, with `MALLOC_PERTURB_=165` so that memory nobody constructed holds garbage.

| Run | Steps | Result |
|---|---|---|
| Growth in log analysis | 60 active and 12 prepared transactions with `max_clients=100`, `kill -9`, restart with `max_clients=10`. Once with `new_lfhash=yes`, once with `no`. | The table grew to 75 slots. Every slot had the right group index and an entry pool. The active transactions were undone, the prepared rows stayed locked, and all 12 prepared transactions committed. Clean stop, `checkdb -S` passed. |
| Growth after the locks are back | 12 prepared transactions, restart with `max_clients=10` under gdb | One growth from 15 to 24 slots in `logtb_keep_free_indices_after_recovery ()`, with 12 slots holding row locks. Another session still timed out on such a row. 6 commits and 6 rollbacks gave the right data. Normal exit, `checkdb -S` passed. |
| Function level | The real functions under ASan and LSan, debug and release flags: growth 5, 9, 20, a failed table allocation, a failed slot allocation, a retry, finalize | No error and no leak |

Why it is safe:

- `group` is the last member, and a `static_assert` checks it. Every member before it is copied, and the pointers it holds move to exactly one owner.
- A `lock_group` with no open section and no thread inside equals a new one. Growth never happens inside a section or a lock call.
- Growth happens only before `LOG_RESTARTED`. The deadlock daemon does nothing until the server is up. `LK_ENTRY` names its owner by index, so no pointer into the old table remains.

## Other safety facts

| # | Safety fact | Evidence |
|---|---|---|
| F1 | Each allocation has one construction, and each free has one destruction or a `static_assert` that none is needed. This includes the failure paths. | Source, all sites |
| F2 | No initial value is lost. `DISK_CACHE`, `PGBUF_BCB`, `CSS_CONN_ENTRY` and `OR_INDEX` are all zero after `placement_new ()` on memory filled with `0xAA`. `OR_ATTRIBUTE` is zero up to `auto_increment`, and its constructor sets the three members after that. | Executed: probe, debug and release flags |
| F3 | The NULL OID in `serial_obj` reaches no new reader. The only reader, `heap_set_autoincrement_value ()`, uses the attributes of the current representation, which had this value before. | Source: `heap_file.c:27607-27759` |
| F4 | The six entry types do the same work as before on the old lock-free path, except that the spage mutex is now destroyed. The callers of `f_free` did not change. | Source. Executed: `new_lfhash=no`, confirmed as `OLD` with gdb |
| F5 | `list_ht_no = -1` in the XASL constructor changes nothing on the default path. Insert already sets it before the entry is visible. | Source: `xasl_cache.c:1893` |
| F6 | `SHOW ACTIVE LOG HEADER` cannot read a torn `append_lsa` or `eof_lsa`. Every writer that can run beside a query holds LOG_CS in write mode. The writers outside `log_page_buffer.c` run only in boot, recovery or standalone. | Source: all writers |
| F7 | No log record, replication item, wire format or disk layout changes. `applylogdb` gets the same three initial values in `LOG_ZIP`. | Source |

## Checks run

| Check | Result |
|---|---|
| Full `debug_gcc` build of the head | Passed, no new warning in the changed code |
| Changed files compiled for server, SA and CS, debug and release flags | Passed. A `strncpy` warning at `disk_manager.c:7115` under hand-assembled release flags is the same on the base. The CI release build passed. |
| Filter index and partition DML, 6 sessions, both `new_lfhash` modes, then DDL, clean stop, `checkdb -S` | Passed. Counts with and without the index agree (373). |
| `cubrid-static-check` | One new item: the `memcpy` of `LK_TRAN_LOCK`, which is intended. cppcheck timed out on `object_representation_sr.c`. |

## Notes, not findings

- **SYS-1, optional hardening.** If a growth fails partway and a later call asks for fewer slots than are already initialized, the move loop writes past the new table (`lock_manager.c:1543`). ASan shows it when the function is called directly. No server path does this, because every failed growth ends the process. The base has the same hazard as an out-of-bounds read in `lock_finalize_tran_lock_table ()`. `assert (total_indices >= lk_Gl.init_state.tran_lock_table_initialized_count)` would document the rule.
- `qmgr_allocate_tran_entries ()` still moves live mutexes with `realloc ()` on the same path. The PR deletes the comment that said so. The issue does not list this place.

## Existing problems outside this PR

- `checkdb -S` on a debug build aborts at `vacuum.c:4044` while a prepared 2PC transaction is undecided. The merge base aborts the same way in the same scenario. This matches the open issue [CBRD-28198](https://jira.cubrid.org/browse/CBRD-28198).
- Unverified: `lock_is_never_victim ()` compares the index with `config.num_trans` (`MAX_NTRANS`), but indices go up to `MAX_NTRAN_INDICES`. A transaction with a higher index is then never treated as protected from the deadlock detector. The PR does not touch this code.

## CI

In [run 52454289143](https://github.com/CUBRID/cubrid/actions/runs/52454289143), `build (debug)`, `build (release)`, `test_sql`, `test_medium` and `test_sql_by_cci` passed. `test_shell` failed in two cases. `cubrid-tc-health` classes both as flaky, with no likely new failure:

- `shell/_40_guava/cbrd_26470/15_compile_id_missing` (13 failures in 14 days, 12 PRs)
- `shell/_40_guava/cbrd_28971` (96 failures in 14 days, 60 PRs)

This review did not examine those two failures itself.

## Coverage

| Paths | Question | Result |
|---|---|---|
| `area_alloc.c`, `object_representation_sr.[ch]`, `connection_cl.cpp`, `connection_sr.c`, `disk_manager.c`, `page_buffer.c`, `log_compress.c` | Construction, destruction, lost values, cost | Complete (systems reviewer) |
| `filter_pred_cache.c`, `xasl_cache.c`, `session.c`, `double_write_buffer.cpp`, `slotted_page.c`, `lock_manager.c` (`lk_res`) | Old lock-free path, reclamation, shutdown | Complete (concurrency reviewer) |
| `log_storage.hpp` | Torn header copy, client tools | Complete (concurrency reviewer) |
| `lock_manager.c` (growth) | Lost, leaked or stale state | Complete: both reviewers independently, and the coordinator at run time |

Two reviewers took part: systems and storage (Opus), and concurrency, recovery and HA (Sonnet).

Limits:

- The runtime tests used a debug build. No whole server ran under ASan.
- The cost of construction was judged from source. It is paid at startup, when a representation is loaded, and in recovery.
- No HA pair was run.
- The client paths of `AREA_BLOCK` and `CSS_CONN_ENTRY` ran only as part of ordinary `csql` use.

## Budget

Bounded mode with a target of about 40 tool calls for each reviewer. The concurrency reviewer used 50. No hard cap was enforced, and token use was not measured.
