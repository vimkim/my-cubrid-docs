# reviewer-tc report — CUBRID/cubrid-testcases-private-ex#5484 (accompanies CUBRID/cubrid#8977)

(Saved by the coordinator from the in-process subagent's final text, lightly condensed for formatting with all findings, locations and evidence preserved; model sonnet, effort xhigh, ~76 tool calls.)

**Verdict.** The TC covers every bug path in the engine PR description (G, D, K, N, C2, server UPDATE trigger, flashback). By source analysis it should fail on base develop; no determinism defect found. The format checker checked no file (shell suite skipped), so rulebook evidence is the manual pass. No P0/P1/P2. All findings P3. Static review complete; nothing executed.

## Pinned identity
- TC PR #5484: merge-base `8d58f66aa6b881f59cc542cec6a99da34e52938a`, head `13641eaef58188f46f6748b9742856fbec3068db` (worktree HEAD matches).
- Engine PR #8977: head `748a332fd2`, base `328cd2326e`.
- TC commits: `687a1daba0` (bot init), `80c3ca0411` (TC, by the engine author), `13641eaef5` (merge develop).

## Inspected
TC files `shell/_06_issues/_26_2h/cbrd_27922/cases/cbrd_27922.{sh,c,answer}`; rulebook `AGENTS.md`, `shell/AGENTS.md`, `shell/rules/test-perspectives.md`, `shell/rules/writing-rules.md`; CTP helpers (local copy, older than CI); neighbour TCs cbrd_28072, cbrd_28307, cbrd_26911, cbrd_27078, cbrd_24756, cbrd_27026, cbrd_27081, cbrd_27172, cbrd_26989; engine `src/api/cubrid_log.{h,c}`, `util_cs.c`, `flashback_cl.c`, `flashback.c`, `locator_sr.c`, `work_space.{c,h}`, `query_cl.c`, `execute_statement.c` (head and base). Jira read-only (Type Correct Error).

## Commands and results
1. `cubrid-tc-rules-check --repo /home/vimkim/gh/cb/CBRD-27922-pr-5484 --branch 13641eaef58188f46f6748b9742856fbec3068db --base 8d58f66aa6b881f59cc542cec6a99da34e52938a`
   ```
   skipped: shell/_06_issues/_26_2h/cbrd_27922/cases/cbrd_27922.answer: rules not implemented for this suite
   skipped: ...cbrd_27922.c: rules not implemented for this suite
   skipped: ...cbrd_27922.sh: rules not implemented for this suite
   sql/rules/writing-rules.md [warning] rule=cubrid-tc-rules-check#rulebook-sync rulebook-missing: the base has no sql/rules/writing-rules.md; this checker follows that rulebook
   PASS: 0 error(s), 1 warning(s), 0 waived, 0 TC file(s) checked, 3 skipped
   exit=0
   ```
   `--json`: `"result": "PASS"`, `{error:0, warning:1, checked_files:0, skipped_files:3}`, exit 0.
2. `bash -n cbrd_27922.sh` → syntax-ok; `shellcheck -s bash` → style notes only.
3. `LC_ALL=C sort -c cbrd_27922.answer` → sorted-ok; ASCII, no CR.

## Rulebook check
Placement/name OK (`_26_2h`, Correct Error); DESCRIPTION block OK; `init.sh`/`init test` OK; quoted heredocs OK; port via `get_cubrid_port_id` + localhost OK; createdb sizes OK; `change_db_parameter "supplemental_log=1"` restored by `finish` OK; only wait `sleep 1` with reason OK; baseline before action OK; `/dev/null` stdin for deletedb OK; no `exit` at normal end OK; answer normalised (no trid/time/path, `LC_ALL=C` sort) OK; helper compiled at run time with `xgcc -lcubridcs` as in neighbours OK; cleanup order partly OK.

### Rulebook violations (all P3)
- **R1** leftover `*_temp_diff`: `compare_result_between_files` → `diff_ignore_lineno` creates `cbrd_27922.result_sorted_temp_diff` and `cbrd_27922.answer_temp_diff`, never removed; final `rm -f` (`cbrd_27922.sh` ~line 107) omits them. Neighbours remove them (cbrd_27172, cbrd_26989, apis_1124, apis_1125). Fix: add `*_temp_diff` to `rm -f`.
- **R2** TC PR process: title still bot default; body lacks Jira link and NOK-on-base/OK-with-fix and release/debug statement (they are in the engine PR); commit message should start `Add shell testcase for …` and has empty body.
- **R3** abort paths (`write_nok server.log`, `write_nok xgcc.log`) leave createdb/server/xgcc/csql logs; neighbours use one cleanup function.
- **R4** no explicit setup verdicts/diagnostics (createdb, csql success, supplemental_log effect); false pass impossible (exact answer), but a NOK shows only the diff since csql logs are deleted.
- **R5** (question) no standalone-mode run; CDC needs a server, so may not apply.
- **R6** style: magic numbers for data_item_type; pre-sorting only own side; DB created directly in `cases/` (accepted practice).

## Validity
| Claim | Fact | Source | Level |
|---|---|---|---|
| Base fails G, D, K, N | Base bit from `cdc_Trigger_involved`, cleared in `execute_query`, set only by `prepare_and_execute_query`/`insert_local`; workspace-only trigger actions emit type 1; answer expects 4 | base `query_cl.c:183-186`, `execute_statement.c:3501,15901`; head `work_space.c:1692-1715,5305` | 3 |
| Base fails C2 | base overwrites bit each `ws_dirty`; trigger subquery sets `cdc_Trigger_involved` → merged record 4; head keeps it user (1) | same | 3 |
| Base fails flashback th | base `default: assert(false)` for 3-5 (debug abort → empty line; release misreads) | `flashback_cl.c` | 3 |
| Controls pass on base | `ta`, `th`, user inserts follow unchanged paths | brief + source | 2 |

Mapping: G→`tg`, D→`td`, K→`tk`, N→`tn`, C2→`tc`, server UPDATE trigger→`th`, flashback→`flashback th:`, Jira repro→`ta` (control). All covered.

Determinism: extraction ends at `create class t_end` DDL marker (not a time loop); no LSA/time/trid in output; sort makes order irrelevant; flashback trid via awk on `DBA`/`dba.th` columns as in neighbours; default flashback window fine; C client bounded buffers (64 classes, 63-byte names), always finalizes; `SUCCESS_WITH_NO_LOGITEM` branch dead but harmless; runtime seconds, worst case far under CI limit; no background processes.

### Validity/coverage observations (P3)
- **V1** engine hunks the TC does not exercise: per-row bit in `locator_force_for_multi_update` (`locator_sr.c:8858`), the new `thread_p->trigger_involved = false` clears, `ws_dirty_keep_trigger_involved`, user-change-clears-trigger-bit branch; also nested/BEFORE triggers, trigger INSERT/DELETE (3/5) through flashback, error exit from a trigger action followed by user DML. Cheap addition: failing trigger action then user insert must print 0.
- **V2** values never compared (only lengths, all int 4); merged C2 record not checked to carry user x and trigger y.
- **V3** client treats `CUBRID_LOG_EXTRACTION_TIMEOUT` (-6) as fatal, so the effective tolerance is ~10 s, not the 120 s the comment claims; cbrd_28072.c retries on -6. Low flake risk.

## Cleared risks / rejected hypotheses
Flaky end-of-log detection; locale/order dependence; leftover DB/conf on normal path (only `_temp_diff` remains); wrong placement; TC unable to detect the regression (for G, D, K, N, C2, flashback th); port/host fragility — all rejected.

## Unresolved
SA-mode supplemental log (R5); whether `tc`/`td` enter multi-update with a mixed-bit batch; author's execution results not re-run.

Coverage: complete as a static review.
