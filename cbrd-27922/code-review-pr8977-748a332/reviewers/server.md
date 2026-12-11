# reviewer-server report — PR #8977 (CBRD-27922), server-side CDC / flashback / recovery / HA

(Saved by the coordinator from the in-process subagent's final text, lightly condensed for formatting with all findings, locations and evidence levels preserved; model sonnet, effort xhigh, ~52 tool calls.)

## Pinned identity
- Engine PR CUBRID/cubrid #8977. Base `328cd2326ea6ebd7346990561507fe9dcb908f73`, head `748a332fd2ad31766159fc52755394bee5e47eac`.
- The worktree `/home/vimkim/gh/cb/CBRD-27922` is at HEAD 748a332fd2.
- No compiling and no servers were run. The maximum evidence level is 3.

## Paths inspected
- `src/transaction/locator_sr.c`: `locator_force_for_multi_update` (8753-8940) and `xlocator_force` (9667-9905), compared with base. Base already set the bit per object (line 9709) and cleared it after each object (9822).
- `src/storage/heap_file.c`: the three supplemental-log sites at 31501-31506, 31711-31715 and 32001-32007 — the only readers of `thread_p->trigger_involved`.
- `src/query/query_manager.c`: set at 1432 and 1945, clear at 1730 and 2038.
- `src/thread/thread_entry.{hpp,cpp}`, `src/communication/network_interface_sr.cpp` (`slocator_force`), `network_interface_cl.c:803`.
- `src/transaction/log_manager.c`: `log_append_supplemental_lsa` (5224-5275), CDC extraction (11586-11700), `cdc_make_dml_loginfo` (13572-13960).
- `src/transaction/flashback.c` (writer), `src/transaction/flashback_cl.c`, caller `src/executables/util_cs.c:5379`.
- `src/api/cubrid_log.{c,h}`, `log_impl.h:937-944`, `log_record.hpp:435-441`.
- Recovery: `src/transaction/log_recovery.c` (2594, 4285, 5232, 6213), `src/transaction/log_append.cpp`.
- Client context: `src/query/query_cl.c`, `src/query/execute_statement.c` (5013, 13520, 19092-19120), `src/compat/db_vdb.c` (3691, 3891, 5782), `src/method/method_query_handler.cpp` (690, 815), `src/sp/sp_context_rules.{hpp,cpp}`, `src/object/trigger_manager.c` (5192, 5281).

## Commands run
All read-only grep/sed/awk/`git show`, exit 0: `grep -rn 'trigger_involved|TRIGGER_INVOLVED|TRIGGER_IS_INVOLVED' src/`; `git show 328cd23:src/transaction/locator_sr.c | grep -n trigger_involved`; `grep -rn 'LOG_SUPPLEMENT_*|LOG_SUPPLEMENTAL_INFO' src/`; `grep -rn 'sp_In_trigger_depth|do_Trigger_involved' src/`; `grep -rln 'setjmp|longjmp' src/`.

## Invariants and safety facts

**S1. `thread_p->trigger_involved` lifecycle (level 3).**
- Setters: query execution with client flag `TRIGGER_IS_INVOLVED` (`query_manager.c:1432`, `1945`); `xlocator_force` per object from `LC_ONEOBJ_IS_TRIGGER_INVOLVED` (`locator_sr.c:9714`, unchanged from base 9709).
- Clearers: query manager only when flag set (1730, 2038); `xlocator_force` after each object (9827, also in base). PR adds clears at both returns of `xlocator_force`, after the multi-update loop, and at the multi-update `error:` label.
- A non-trigger query never writes the field (sticky server field).
- What base leaked: in an `IS_MULTI_UPDATE` area every instance UPDATE hits `continue` at 9720 after the bit was set at 9714 and before the clear at 9827; base left the last skipped row's bit on the pooled worker thread; a later unflagged user DML on that thread (any connection) logged `LOG_SUPPLEMENT_TRIGGER_*`. Thread bit cleared only in `thread_entry::clear_resources` (`thread_entry.cpp:315`). This base defect is fixed by bdf29b338 — a real user-change-as-trigger path.
- Safety fact: after head every path out of `xlocator_force` clears the bit (`locator_sr.c:9886`, `9893`; the first return precedes the set).
- Re-entry on the same `thread_p`: no change beyond base's per-object clear, except degenerate `num_objs == 0` / failure before first object. SA-mode method/SP callback that flushes inside a trigger-involved query was already affected in base; Rule 2 rejects DML inside a query. Narrow, not new.
- Mixed single + multi-update objects: single-object loop runs first, then `locator_force_for_multi_update` (9878); no single-object logging follows the multi-update clear.
- Unresolved: which server thread handles a CS-mode nested callback request (no worse than base either way).

**S2. Per-row bit in `locator_force_for_multi_update` (level 3).**
- Flag source correct: client packs per object from `WS_IS_TRIGGER_INVOLVED(mop)` (`locator_cl.c:4865`), flag travels in descriptor (`locator.c:592`, `642`); `LC_FLAG_TRIGGER_INVOLVED` 0x08 does not overlap `LC_FLAG_HAS_INDEX_MASK` 0x05.
- Supplemental records are written synchronously in `heap_insert_logical`/`heap_delete_logical`/`heap_update_logical`; nothing lazy.
- Work after the loop (index stats, `m_multiupd_stats`, `logtb_tran_update_unique_stats`) logs no supplemental record, so the post-loop clear is safe.
- Base applied the last row's bit to every row; head is per row.
- FK cascades / partition moves inherit the row's bit, same as single-row path.
- The author states a mixed-bit multi-update area was not reproduced from SQL; source argument agrees.

**S3. Recovery (level 3).** `LOG_SUPPLEMENTAL_INFO` is a no-op in analysis/redo/undo (`log_recovery.c:2594`, `4285`, `5232`) and record skipping (`6213`). Layout unchanged; only `rec_type` chosen at write time changes; payload identical for normal/trigger pair (`log_manager.c:5237-5265`). Vacuum has no reference. Nothing in recovery/vacuum reads the bit or the DML type.

**S4. HA (level 3) — not applicable.** `thread_p->trigger_involved` read only at the three heap_file.c sites; supplemental types consumed only by heap_file.c, log_manager.c (CDC), flashback.c, and recovery/append no-ops. HA repl (`repl_log_insert`, `log_append_repl_info`) does not use the bit; `xlocator_repl_force` never sets it.

**S5. `flashback_cl.c` (levels 2-3).**
- `CDC_DML_TYPE` INSERT=0..TRIGGER_DELETE=5 (`log_impl.h:937`); `FLASHBACK_DML_TYPE` matches; `cubrid_log.c:1773` passes it through.
- Identical byte layout: `cdc_make_dml_loginfo` shares case labels per pair (`log_manager.c:13825-13829`, `13847-13850`, `13949-13952`); print functions take only `&ptr`.
- Release-build bug fixed: the `default` branch that did not advance `ptr` is removed; range check returns `ER_FAILED`.
- Nit: new `return ER_FAILED` has no `er_set`/message; `util_cs.c:5379` goes to `error_exit` with `EXIT_FAILURE` silently after partial output (same as existing `ER_FLASHBACK_INVALID_CLASS` path).
- Nit: `dml_type < FLASHBACK_INSERT` may be always-false for an unsigned-underlying enum (`-Wtype-limits`); functionally correct.

**S6. Server-side DML from trigger action statements (level 3 + author runtime evidence).**
- Server learns trigger involvement only from `TRIGGER_IS_INVOLVED`, added in `prepare_and_execute_query` (`query_cl.c:239-242`, kept) and `do_insert_at_server` (`execute_statement.c:13522`).
- `do_scope` sets `do_Trigger_involved = true` (`execute_statement.c:19092`); trigger action statement reaches `prepare_and_execute_query` with the flag → H/I stay 0,4.
- Removed `cdc_Trigger_involved = false` in `execute_query` was read only by `ws_dirty`; no server effect. `execute_query` never sent `TRIGGER_IS_INVOLVED` in base or head.

## Shared question Q1

**(a) user change as trigger change.**
- Pooled-thread leak path from base closed (`locator_sr.c:9886`, `9893`, `8889`, `8924`). Level 3.
- Server flag set/clear paired in `query_manager.c` 1432-1769 and 1945-2068.
- Unproven residual: client `do_Trigger_involved` is deliberately sticky (`execute_statement.c:19120`) and still drives the server query flag; a user server-side DML sent after a trigger fired within the same top-level statement would carry `TRIGGER_IS_INVOLVED`. No reachable statement shape found; pre-existing, unchanged by the PR.
- Workspace bit gated on `sp_In_trigger_depth > 0`; `sp_depth_guard` is RAII; no longjmp on the path; `sp_reset_context` at `db_admin.c:1125`, `1333`, `1485`.

**(b) trigger-only change as user change.**
- By design: a trigger change merged into an unflushed user-changed object is reported as user (documented in the PR).
- Candidate F1 below.

## Candidate findings

**F1. SP called by a trigger action: server-side DML reported as user change, workspace DML as trigger change.** Proposed P2 or follow-up; server-side half pre-existing.
- Location: `db_vdb.c:3691`, `3891` (`do_Trigger_involved = false` at start/end of `db_execute_and_keep_statement_local`), `method_query_handler.cpp:690`, `815`, `query_cl.c:239`, `work_space.c` `ws_is_trigger_involved()`.
- Preconditions: `supplemental_log=1`, AFTER trigger action `CALL sp()`, SP does INSERT/UPDATE on a class with no trigger (server-side DML); Rule 3 permits DML on an unrelated class.
- Argument: SP DML via `db_execute_and_keep_statement` resets `do_Trigger_involved`; `prepare_and_execute_query` omits the flag; `execute_query` never carries it; server logs 0-2. DML of the same SP on a class with triggers goes through the workspace; after head its bit is 1 (`sp_In_trigger_depth > 0`) → 3-5.
- Impact: CDC client with `ignore_trigger_dml=1` applies the SP's server-side change and the target trigger runs the SP again → duplicate/key conflict.
- Fix direction: SP-callback path sends the flag from `sp_In_trigger_depth > 0` instead of sticky `do_Trigger_involved`.
- Evidence level 3, unproven. Cheapest check: debug CS run with `AFTER INSERT ON a EXECUTE CALL p()` where PL/CSQL `p` does `INSERT INTO b` (no trigger on b); read CDC dml_type of the b row (predict 0; expected 3).
- Replay: none.

**F2. Fragile server thread bit design (pre-existing, hardening, P3).** `query_manager.c:1432-1435`, `1945-1948` set only when true and never write false; any future unpaired set leaks. Suggest assigning from the flag at request start and restoring at end. Level 2.

**F3. Flashback silent failure (nit).** See S5. Level 2.

**F4. Duplicate clears in `locator_force_for_multi_update` (nit).** Harmless defence in depth.

## Rejected hypotheses
- Post-loop clear precedes later logging for the same objects — no supplemental logging after the loop.
- Multi-update area leaves a stale bit — closed by new clears.
- Recovery/vacuum/HA reads the bit or DML type — no consumer.
- Trigger-typed flashback items differ in layout — shared body and print function.
- Server UPDATE in trigger action loses the bit — `prepare_and_execute_query` unchanged.

## Low-probability observations
- `log_manager.c:11645`, `flashback.c:1178` assert `rec_type == LOG_SUPPLEMENT_TRIGGER_UPDATE` when undo record is `REC_ASSIGN_ADDRESS`; release reports `CDC_TRIGGER_INSERT` regardless. The new clear rule could in principle produce a non-trigger UPDATE with `REC_ASSIGN_ADDRESS` undo (OID-reserved object created in a trigger, then changed by a user statement before first flush). No reachable path found, not proven unreachable. Level 2.
- `cdc_make_dml_loginfo` (`log_manager.c:13765`) PK lookup on `dml_type != CDC_INSERT` also for `CDC_TRIGGER_INSERT`; pre-existing, probably harmless.

## Coverage
complete for locator_sr.c, flashback_cl.c, server readers/writers, recovery and HA reasoning. partial for runtime behaviour (CS nested callback thread; Q1(a) residual shapes; F1 unexecuted). Budget ~48-52 tool calls, within target.
