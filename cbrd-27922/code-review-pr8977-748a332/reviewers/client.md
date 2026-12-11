# reviewer-client report — CUBRID/cubrid#8977 (CBRD-27922), Systems + Concurrency

(Saved by the coordinator from the in-process subagent's final text, lightly condensed for formatting with all findings, locations and evidence levels preserved; model opus, effort xhigh, ~75 tool calls.)

No P1–P3 defect on the owned client paths. For shared question Q1, this PR adds no path where a client workspace change gets the wrong CDC kind. Remaining wrong-kind paths are server-side and pre-existing; the author documents all except PE-C3–PE-C5. Evidence is source-only (≤ level 3).

## Pinned identity
Base `328cd2326ea6ebd7346990561507fe9dcb908f73`, head `748a332fd2ad31766159fc52755394bee5e47eac`; worktree clean at head; diff sha256 `9f443c3090eb0fcbc7ee948de3414c42050de5d35d1ab264c3feba882e021ae4`; `gh-pr-info` #8977 OPEN.

## Paths inspected
Changed: `src/object/work_space.c/.h`, `src/transaction/locator_cl.c`, `src/object/trigger_manager.c`, `src/query/execute_statement.c/.h`, `src/query/query_cl.c`. Read for Q1: `src/transaction/locator_sr.c`. Traced: `src/sp/sp_context_rules.hpp/.cpp`, `src/compat/db_admin.c`, `src/compat/db_vdb.c`, `src/object/object_template.c`, `object_accessor.c`, `authenticate_access_class.cpp`, `virtual_object.c`, `src/communication/network_cl.c`, `src/method/query_method.cpp`, `src/parser/parse_tree.c`, `src/base/system_parameter.c`, `cs/CMakeLists.txt`, `sa/CMakeLists.txt`, `src/compat/db.h`.

## Invariants
**I1 (bit == all changes since last dirty-clear came from a trigger): holds, with conditions.**
- `ws_dirty_internal` (`work_space.c:1681-1714`): first dirtying takes bit from context; later user-context dirtying clears; later trigger-context dirtying keeps.
- Bit not reset when dirty flag clears (`ws_clean` 1762, `WS_RESET_DIRTY` `work_space.h:282`, `ws_clear_internal` 3541, decache) — safe because next first dirtying re-sets from context.
- Direct `WS_SET_DIRTY` users: only `ws_dirty_internal` (1696) and `ws_unhide_new_old_trigger_obj` (4061; `is_vid` proxies only, `vid_flush_instance` only cleans, `virtual_object.c:2150-2185`); no raw `->dirty = 1`.
- Lock-only dirtying that re-cleans: `access_object` (`object_template.c:842-854`), template pre-trigger path (2517-2531), `update_object_by_oid` (`execute_statement.c:9529-9540`), `obj_delete` (`object_accessor.c` ~2149-2182).
- `supplemental_log` not user-changeable at runtime (`system_parameter.c:4797-4800`).

**I2 (`sp_In_trigger_depth > 0` exactly while trigger conditions/actions run): holds.**
- `eval_condition`/`eval_action` called only in `execute_activity` (`trigger_manager.c:5204`, `5229`) under `sp_depth_guard` (5192).
- `execute_activity` callers: `tr_execute_activities` (5288), `run_user_triggers` (5356; COMMIT/ROLLBACK/ABORT/TIMEOUT), `tr_execute_deferred_activities` (6222; deferred at commit via `tran_commit` `transaction_cl.c:307` before flush, and `EXECUTE DEFERRED`).
- `pt_exec_trigger_stmt` called only from `eval_condition`/`eval_action` (4798, 5065).
- RAII only (`sp_context_rules.hpp:229-252`); `sp_reset_context` (`sp_context_rules.cpp:999`) only at restart (`db_admin.c:1125`), shutdown (1333), session end (1485); no guard-crossing longjmp (`parse_tree.c:263-268`, `compile.c:391`).
- SP called from a trigger action runs on the same client thread under the guard (`network_cl.c:1405` CS, `query_method.cpp:182` SA).

**I3 (removal of `cdc_Trigger_involved` and BACKUP/RESTORE): safe.** Only base reader was `ws_is_trigger_involved` (`work_space.c:5256` at base); no remaining refs at head. Server flag `TRIGGER_IS_INVOLVED` still from `do_Trigger_involved` (`query_cl.c:239-242`, `execute_statement.c:13520-13522`); trigger action server DML reaches `prepare_and_execute_query` (`execute_statement.c:10801`, `10526`). SP SQL inside trigger uses `execute_query` with no flag in base and head. Server behaviour unchanged; only client bit changes.

**I4 (`ws_dirty_keep_trigger_involved` after failed flush): correct.** Only re-dirty path: `locator_cache(..., locator_mflush_set_dirty)` (`locator_cl.c:4230`); all flush entry points via `locator_mflush`/`locator_mflush_force`. Bit packed after `ws_clean` (4757 → 4865); between packing and hook (4053-4231) nothing calls `ws_dirty_internal(false)`; same MOP found (OID reset ~4141). No partial success (`ER_LC_PARTIALLY_FAILED_TO_FLUSH` asserted away at 4091; loaddb ignore lists return success); unilateral abort returns without re-dirty (4094-4125).

**I5 (C/C++, build variants, link): safe.** `work_space.c` uses nothing only from `execute_statement.h` (`mq_fetch_one_real_class` from `view_transform.h:79`; `db.h:38-39` brings `dbi.h`, `parser.h`). `sp_context_rules.hpp` self-contained. `sp_In_trigger_depth` defined without mode guard (`sp_context_rules.cpp:44`). Link: cs `cs/CMakeLists.txt:332`/`343`, sa `sa/CMakeLists.txt:383`/`394`; no other build lists `work_space.c`. `trigger_manager.c` already used `sp_depth_guard` at base (C++). Bitfield write fine. CI debug/release builds pass (run 48081081870).

## Safety facts
| ID | Fact | Source | Level |
|---|---|---|---|
| SF1 | Every clean→dirty change of a shipped instance MOP goes through `ws_dirty_internal`, so stale bits never reach a flush | `work_space.c:1696`, `4061`; `work_space.h:270-290`; `virtual_object.c:2150` | 3 |
| SF2 | Every trigger condition and action runs under `sp_depth_guard`; no other entry | `trigger_manager.c:5192`, `5204`, `5229`, `5288`, `5356`, `6222` | 3 |
| SF3 | Depth cannot stay > 0 after a trigger | `sp_context_rules.hpp:229-252`; `db_admin.c:1125`, `1333`, `1485`; `parse_tree.c:263-268` | 3 |
| SF4 | Packed bit equals MOP bit at re-dirty; only re-dirty path keeps it | `locator_cl.c:4757`, `4865`, `4053-4231`, `4035-4038` | 3 |
| SF5 | `do_flush_before_trigger` flushes user changes before every trigger action (and routine-calling condition) except while `do_Unique_check_deferred > 0`, limiting user/trigger merging to that case | `trigger_manager.c:4784`, `4969`; `execute_statement.c:19052-19061` | 2 |
| SF6 | Lock-only dirtying paths re-clean, so a later first change sets the bit from its own context | `object_template.c:842-854`, `2517-2531`; `execute_statement.c:9529-9540`; `object_accessor.c` ~2149-2182 | 2 |

## Commands run (read-only, exit 0)
`git rev-parse HEAD`; `git status --short` (empty); `sha256sum <(git diff …)`; `grep -rn "trigger_involved|TRIGGER_INVOLVED" src`; `grep -rn "WS_SET_DIRTY|WS_RESET_DIRTY|->dirty = " src` → `work_space.c:273, 1696, 1772, 3541, 4026, 4061`; `grep -rn "ws_dirty (" src` → 19 sites (instance-level: `object_template.c:2678`, `work_space.c:3340`, `locator_cl.c:5683`, `5945`, `virtual_object.c:259`, `885`); `grep sp_In_trigger_depth|sp_depth_guard|sp_reset_context`; `git grep "cdc_Trigger_involved|CDC_TRIGGER_INVOLVED" HEAD` → none; `grep -rn "do_Trigger_involved *="` → `db_vdb.c:3691`, `3891`, `execute_statement.c:5013`, `5015`, `19092`, `row_snapshot_cl.cpp:756`; CMakeLists grep → cs and sa only; `gh pr checks 8977`, `gh run view 48081081870 --json headSha` → headSha 8a3e608ff9 (comment-triggered run).

## Candidate findings introduced by this PR
None at P1–P3.
- **OBS-C1 (P4, hardening):** the trigger bit outlives the dirty flag; correctness relies on every clean→dirty going through `ws_dirty_internal` (SF1). Suggest a comment at `WS_SET_DIRTY` (`work_space.h:270`). Optional.
- **OBS-C2 (design, documented):** AND-merge reports trigger change on an already user-dirty object as user (duplicate rather than lose); by SF5 reachable only while `do_Unique_check_deferred > 0` (author's C/C2).

## Q1 (independent)
**(a) user change as trigger change:** no client workspace path after this PR (SF2–SF4, SF6). Server remnants not introduced: PE-C1 stale `do_Trigger_involved` within one top-level statement (`query_cl.c:239-242`, `execute_statement.c:13520`, `19092`, `19120`; reset per statement in `db_vdb.c:3691/3891`); multi-row server batch last-object flag at base, fixed per row by this PR (`locator_sr.c:8858`). The PR also removes a base-only cause (client bit seeded from possibly stale `do_Trigger_involved` via `cdc_Trigger_involved`).
**(b) trigger-only change as user change:** client only via the documented merge (OBS-C2) or lock-only dirtying outside protected paths (`db_lock_write` `cas_function.c:1530`, `obj_find_unique` with `AU_FETCH_UPDATE`) without intervening flush (SF5 normally prevents); base equal or worse. Server PE-C2: SP SQL in a trigger via `execute_query` without flag → user change; same at base; author defers to CBRD-27956.

## Pre-existing (not introduced)
- PE-C1 stale `do_Trigger_involved` server flag. Level 2.
- PE-C2 SP SQL in trigger reported as user change. Level 2.
- PE-C3 lock-only dirtying via `db_lock_write`/`obj_find_unique(AU_FETCH_UPDATE)` flushes a no-change user UPDATE. Level 2.
- PE-C4 `ws_clean` no-op for pinned objects (`work_space.c:1770-1777`) → resent; no wrong kind found. Level 2.
- PE-C5 `au_fetch_class` failure after successful force (`locator_cl.c:4196-4231`) re-dirties all objects → duplicate next flush; bit now kept consistent. Level 2.
- Outside scope: `flashback_cl.c` enum read via `(int *)`; `< FLASHBACK_INSERT` may be always false; upper bound still catches bad values.

## Rejected hypotheses
User change reaching `ws_dirty` with depth > 0 (`object_template.c:2505-2565`, `2676-2706`) — level 3; depth left > 0 on error — level 3; bit changed between packing and re-dirty — level 3; link failure — level 3; runtime `supplemental_log` change — level 2; vid delayed dirtying — level 2.

## Open questions
1. CS-mode SP callbacks: nested `LC_FORCE` on the same server thread as an outer trigger-flagged query? (`locator_sr.c:9827` pre-existing; 9886 new.)
2. Does CDC drop supplemental records written inside a failed, aborted `xlocator_force` sub-operation? Pre-existing.
3. Which commit run 48081081870 built.

Coverage: complete for assigned paths and I1–I5; Q1 answered. ~55 tool calls.
