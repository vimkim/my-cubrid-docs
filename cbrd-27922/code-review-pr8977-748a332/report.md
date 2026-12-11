# Code review: CUBRID/cubrid#8977 + CUBRID/cubrid-testcases-private-ex#5484 (CBRD-27922)

**Goal.** This is the first full review (Batch 6 Unit 17) of the engine change and its testcase. The change makes CDC report a change that a trigger action makes only in the client workspace as a trigger change (dml_type 3–5), not a user change (0–2). It also makes flashback accept dml_type 3–5.

**Most consequential result.** We found no confirmed defect in either PR. Two engine reviewers on different models answered the central safety question independently, and both reached the same answer. The question was: after this change, can a user change go out as a trigger change (which a replicating CDC client with `ignore_trigger_dml=1` would lose), or can a trigger-only change go out as a user change (which would be applied twice)? Both found that the PR adds no new path of either kind. It also closes two base paths of the first kind. The wrong-kind paths that remain are server-side, existed before the PR, and are outside its scope (see "Pre-existing").

## Verdict and follow-up

| Item | Engine #8977 | TC #5484 |
|---|---|---|
| Verdict | `no-confirmed-findings` | `no-confirmed-findings` |
| Confirmed findings | 0 | 0 |
| Non-blocking notes | P3/nit: N1–N4 | P3: T1–T5 |
| Follow-up review required | **no**. The pre-existing items below are optional follow-ups. They do not block the merge. | **no** |

- **Coverage limit.** The requester did not allow local compilation, so no probe ran against a local build of this head. The evidence is a source-path analysis (level 3) plus the existing CI run at the exact heads.
- **CI run.** [run 48081081870](https://github.com/CUBRID/cubrid/actions/runs/48081081870) built engine `748a332fd2ad31766159fc52755394bee5e47eac` and TC `13641eaef58188f46f6748b9742856fbec3068db` in debug and release. It ran the new TC `cbrd_27922.sh`, which passed. Chronicle snapshot 295498 records `engine_sha` and `testcase_sha` equal to the reviewed heads.

## Pinned scope

- **Engine.** CUBRID/cubrid#8977 by hornetmj.
  - Base `develop` `328cd2326ea6ebd7346990561507fe9dcb908f73` (the merge base). Head `748a332fd2ad31766159fc52755394bee5e47eac`.
  - `git diff 328cd2326ea6ebd7346990561507fe9dcb908f73 748a332fd2ad31766159fc52755394bee5e47eac`: 9 files, +77/−53. Output sha256 `9f443c3090eb0fcbc7ee948de3414c42050de5d35d1ab264c3feba882e021ae4`.
  - Commits: 9db0d343ef (core), a84ac6349a (flashback), bdf29b338c (server thread bit), 748a332fd2 (merge of develop).
- **TC.** CUBRID/cubrid-testcases-private-ex#5484 (branch `tc/pr-8977`; the content commit 80c3ca0411 is by the engine author).
  - Merge base `8d58f66aa6b881f59cc542cec6a99da34e52938a`. Head `13641eaef58188f46f6748b9742856fbec3068db`.
  - It adds 3 files under `shell/_06_issues/_26_2h/cbrd_27922/cases/`.

## What changed and why it is safe

| Changed behaviour | Safety fact | Source (head) | Level |
|---|---|---|---|
| `ws_is_trigger_involved()` is now `sp_In_trigger_depth > 0` (it was the last query's `cdc_Trigger_involved`) | Every trigger condition and action runs under the RAII `sp_depth_guard`, and nothing reaches them another way. This holds for immediate, statement, COMMIT/ROLLBACK/ABORT/TIMEOUT user triggers, deferred triggers, and SPs called from a trigger. The depth is reset only at restart, shutdown, or session end, and no longjmp crosses the guard. | [`trigger_manager.c:5192`](https://github.com/CUBRID/cubrid/blob/748a332fd2ad31766159fc52755394bee5e47eac/src/object/trigger_manager.c#L5192), callers at 5288/5356/6222; `sp_context_rules.hpp:229-252`; `db_admin.c:1125,1333,1485` | 3 |
| `ws_dirty` sets the bit from context only when the object first becomes dirty. A user change on an already dirty object clears it. | Every clean→dirty transition of a shipped instance MOP goes through `ws_dirty_internal`. The only other `WS_SET_DIRTY` is the vid unhide path, and vid objects are never shipped with LC flags. So a stale bit never reaches a flush. Lock-only dirtying paths clean the object again. | [`work_space.c:1681-1714`](https://github.com/CUBRID/cubrid/blob/748a332fd2ad31766159fc52755394bee5e47eac/src/object/work_space.c#L1681), 4061; `object_template.c:842-854,2517-2531`; `execute_statement.c:9529-9540` | 3 |
| After a failed flush, `ws_dirty_keep_trigger_involved` keeps the bit the failed flush sent | `locator_mflush_set_dirty` is the only re-dirty path. The bit is packed after `ws_clean` and nothing changes it before the hook runs. There is no partial success. | `locator_cl.c:4757,4865,4053-4231` | 3 |
| `cdc_Trigger_involved` and the BACKUP/RESTORE macros are removed | `ws_is_trigger_involved` was the only reader. The server flag `TRIGGER_IS_INVOLVED` is still derived from `do_Trigger_involved`, unchanged, so a server UPDATE in a trigger action still reaches `prepare_and_execute_query` with the flag. | `query_cl.c:239-242`; `execute_statement.c:13520,19092` | 3 |
| Server: `locator_force_for_multi_update` takes the trigger bit per row | The client packs the flag per object (`LC_FLAG_TRIGGER_INVOLVED` = 0x08, which does not overlap the index mask). Supplemental records are written synchronously inside `heap_*_logical`. Nothing after the loop writes a supplemental record. | [`locator_sr.c:8858`](https://github.com/CUBRID/cubrid/blob/748a332fd2ad31766159fc52755394bee5e47eac/src/transaction/locator_sr.c#L8858); `locator_cl.c:4865`; `heap_file.c:31501,31711,32001` | 3 |
| Server: `thread_p->trigger_involved` is cleared on both returns of `xlocator_force` and in the multi-update error path | Base leaked the bit on a pooled worker thread. Each multi-update instance hit `continue` after the per-object set and before the per-object clear, so a later unflagged user DML from any connection was logged as `LOG_SUPPLEMENT_TRIGGER_*`. At head every exit clears the bit. Nested-request behaviour is the same as base. | `locator_sr.c:9886,9893,8889,8924`; `thread_entry.cpp:315` | 3 |
| Flashback prints dml_type 3–5 like 0–2 and rejects unknown types | `CDC_DML_TYPE` is 0..5 and `FLASHBACK_DML_TYPE` matches it. Each normal/trigger pair shares one `cdc_make_dml_loginfo` body and one print function, so the byte layout is identical. The release-build `default` that never advanced `ptr` is gone. | `log_impl.h:937-944`; `log_manager.c:13825-13952`; `flashback_cl.c:1157-1180` | 3 |
| Removing the include of `execute_statement.h` from `work_space.c` | `work_space.c` uses no symbol declared only there. `sp_context_rules.cpp` is linked into both cs and sa next to `work_space.c`. CI built debug and release at head. | `cs/CMakeLists.txt:332,343`; `sa/CMakeLists.txt:383,394` | 3 (+ CI build) |

**Not applicable.** No recovery, HA, or storage path depends on the changed state:

- **Recovery and vacuum.** Analysis, redo, and undo treat `LOG_SUPPLEMENTAL_INFO` as a no-op (`log_recovery.c:2594,4285,5232,6213`). The record layout is unchanged; only the `rec_type` value chosen changes. Vacuum has no reference to it.
- **HA.** `thread_p->trigger_involved` is read only at the three supplemental sites in `heap_file.c`. The repl log and `xlocator_repl_force` never use it.
- **Storage and performance.** The PR touches no page, I/O, or buffer code. `ws_dirty` gains one O(1) branch.

## Shared challenge Q1 (independent answers)

| Reviewer (model) | (a) user change reported as trigger change | (b) trigger-only change reported as user change |
|---|---|---|
| reviewer-client (opus) | No client workspace path after the PR. The PR removes the base cause where the client bit was seeded from a stale `do_Trigger_involved`. | Only through the documented merge, where a trigger change lands on an object that already has an unflushed user change and is reported as a user change. `do_flush_before_trigger` flushes user changes first except while `do_Unique_check_deferred > 0`, which limits this to the author's cases C and C2. The PR chooses "apply twice rather than lose". |
| reviewer-server (sonnet) | The base pooled-thread leak is closed. The server flag set and clear are paired in `query_manager.c`. A residual risk from the sticky `do_Trigger_involved` is pre-existing and unchanged. | The same design merge. Server DML from an SP called by a trigger is reported as a user change; this is pre-existing (see P-2). |

The two answers agree, and we found no divergent root cause.

## Confirmed findings

None.

## Non-blocking notes (engine)

- **N1 (nit) Flashback fails silently on an unknown type.** The new range check returns `ER_FAILED` with no `er_set` and no message. The caller (`util_cs.c:5379`) then exits `EXIT_FAILURE` after partial output with no explanation. The existing `ER_FLASHBACK_INVALID_CLASS` path behaves the same way. Suggestion: set an error or print a message.
- **N2 (nit) Lower bound may never be true.** `dml_type < FLASHBACK_INSERT` can be always false when the enum's underlying type is unsigned, and `-Wtype-limits` may warn. Negative values still fail the upper bound, so the check is functionally correct. Suggestion: compare an `int` copy, or drop the lower bound.
- **N3 (P4 hardening) Undocumented invariant.** The trigger bit outlives the dirty flag. Correctness depends on every clean→dirty transition going through `ws_dirty_internal`, which no comment states. Suggestion: add one comment next to `WS_SET_DIRTY` in `work_space.h`.
- **N4 (nit) Duplicate clears.** The clears after the multi-update loop and at its `error:` label repeat the clears that `xlocator_force` does on both returns. This is harmless; it could keep a single owner.

## Unverified observations (low reachability, non-blocking)

- **O1. Possible debug assert in CDC and flashback extraction.**
  - `log_manager.c:11645` and `flashback.c:1178` assert `rec_type == LOG_SUPPLEMENT_TRIGGER_UPDATE` when the undo record is `REC_ASSIGN_ADDRESS`.
  - Head can produce a non-trigger UPDATE on such a record. That needs an object created by a trigger in the workspace that gets a permanent OID before its first flush, followed by a workspace-only user change before that flush. A server query in between would flush it first.
  - Release builds report `CDC_TRIGGER_INSERT` either way, as in base.
  - Base could already produce the same record type for a user-created reserved-OID object.
  - We found no SQL path. Evidence level 2.
  - Cheapest check: a debug CS run where a trigger inserts a row that another new object references, followed by `UPDATE OBJECT` on that row before the flush.
- **O2. Engine hunks the TC does not exercise.** The author states this in the PR. These hunks are argued from source by both reviewers, and each is equal to or better than base:
  - the per-row bit in the multi-update path;
  - the new clears of the server thread bit;
  - `ws_dirty_keep_trigger_involved`;
  - the branch where a user change clears a bit that a trigger set.

## Pre-existing (not introduced; optional follow-up)

- **P-1. Sticky `do_Trigger_involved`.** Within one top-level statement, later user server DML can still carry `TRIGGER_IS_INVOLVED`. It is reset per statement at `db_vdb.c:3691,3891`. The PR does not change it.
- **P-2. SQL from an SP inside a trigger action.** It goes through `execute_query` without the flag, so it is reported as a user change. After the PR, workspace DML by the same SP is reported as a trigger change, which is correct. The author defers this to CBRD-27956.
- **P-3. Lock-only dirtying.** `db_lock_write` and `obj_find_unique(AU_FETCH_UPDATE)` can flush a no-change user UPDATE.
- **P-4. Pinned objects.** `ws_clean` does nothing for pinned objects, so they are resent. We found no wrong kind as a result.
- **P-5. `au_fetch_class` failure after a successful force.** It re-dirties every object in the area, so the next flush duplicates them. The bit stays consistent.
- **P-6. Server thread bit design.** It is set only when the flag is true and never assigned false per request. A future unpaired set would leak again. Suggestion: assign it from the request flag on entry.

## TC #5484

- **Coverage of the engine PR's cases.** The TC covers all of them, each with a scenario whose answer differs on base: G (`tg`), D (`td`), K (`tk`), N (`tn`), C2 (`tc`), the server UPDATE trigger (`th`), and flashback of `th`. The Jira reproduction `ta` is a control.
- **No determinism defect.** Extraction ends at a `create class t_end` DDL marker, not on a timer. The output has no trid, LSA, or time, and it is sorted with `LC_ALL=C`. `cubrid.conf` is restored by `finish`.
- **Rules checker.** `cubrid-tc-rules-check --repo … --branch 13641eaef58188f46f6748b9742856fbec3068db --base 8d58f66aa6b881f59cc542cec6a99da34e52938a` → `PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 3 skipped`, exit 0. Shell TCs are skipped, and the warning is about the `sql/` rulebook. We therefore checked the shell rulebook by hand.
- **CI.** Run 48081081870 passed the TC at the exact heads (debug shell shard 06).

Non-blocking P3 notes:

- **T1. Leftover diff files.** `compare_result_between_files` leaves `cbrd_27922.result_sorted_temp_diff` and `cbrd_27922.answer_temp_diff`. Add `*_temp_diff` to the final `rm -f`, as cbrd_27172 and cbrd_26989 do.
- **T2. Abort-path cleanup.** The `write_nok` abort paths leave `createdb.log`, `server.log`, `xgcc.log`, and `csql*.log`. Use one cleanup function for every exit.
- **T3. Thin diagnostics on NOK.** A NOK shows only the diff, because the csql logs are deleted. Consider `write_nok` of `csql.log` on a compare failure, or a `paramdump` check of `supplemental_log`.
- **T4. Weak value checks.**
  - The TC compares only changed-column lengths (int, 4), never values. The merged C2 record is not checked to carry the user's x and the trigger's y.
  - The C client treats `CUBRID_LOG_EXTRACTION_TIMEOUT` (-6) as fatal, so the effective tolerance is about 10 s, not the 120 s that the comment says. `cbrd_28072.c` retries on -6.
- **T5. Process.**
  - The TC PR still has the bot default title, and its body has no Jira link or NOK/OK statement; the engine PR carries these.
  - The commit subject does not follow `Add shell testcase for …`.

## Checks run

| Check | Revision | Result | Artifact |
|---|---|---|---|
| Diff identity against the staged patch | 328cd23…→748a332… | match (index abbreviation only) | manifest |
| `cubrid-static-check --no-clang-tidy` | same | not run: no `compile_commands.json`, and configure is forbidden (exit 2) | evidence/static-check.err |
| `cubrid-tc-rules-check` (text and `--json`) | TC 13641ea vs 8d58f66 | PASS, 0 files checked, 3 skipped, exit 0 | reviewers/tc.md |
| `bash -n`, `shellcheck`, `LC_ALL=C sort -c` on the TC | TC 13641ea | syntax ok, style notes only, answer sorted | reviewers/tc.md |
| Existing CI: `cubrid-ci status 8977`, `gh pr checks` | engine 748a332 | builds pass. test_sql, test_shell, and sql_by_cci fail on 3 TCs, all classified PR-unrelated (2 flaky, 1 untriaged repeated across 135 PRs, 0 suspected new) | evidence/cubrid-ci-status.txt, evidence/tc-health-8977.txt |
| `cubrid-tcc history` for `cbrd_27922.sh` | engine 748a332 + TC 13641ea | PASS (snapshot 295498, debug) | evidence/tcc-history-cbrd_27922.txt |
| Local build or runtime probe | — | not run (requester constraint) | — |

The `Check TC PRs` failure is the TC Merge Gate, which is expected while TC PRs are open. It is not a code result.

## Coverage, budget, and limitations

- **Coverage.** See [coverage.md](coverage.md). Every changed path has an owner, and every reviewer reported complete coverage for its static assignment.
- **Budget.** Bounded mode with no hard cap enforced. Three reviewers (opus, sonnet, sonnet, all at effort xhigh) used about 75, 52, and 76 tool calls against a target of about 60. Two exceeded it modestly, so the target was not met for them. Per-agent token counts came from the harness: about 207k, 178k, and 221k. The coordinator's usage was not measured. There were no retries.
- **Untested configurations.**
  - No local runtime run. Base NOK and head release results rely on the author's PR evidence.
  - Mixed-bit multi-update batches are not reproducible from SQL, as the author notes.
  - Nested CS callback requests sharing a server thread were not established, but are no worse than base.
- **Snapshot.** The PR head was rechecked before publication; the recheck is recorded in the run's publication progress.

## Artifacts

[manifest.md](manifest.md) · [coverage.md](coverage.md) · reviewer reports [reviewers/client.md](reviewers/client.md), [reviewers/server.md](reviewers/server.md), and [reviewers/tc.md](reviewers/tc.md) · [evidence/](evidence/)
