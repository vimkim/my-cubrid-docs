# Coverage: CUBRID/cubrid#8850 @ a7cc101379e8 (merge base 6a31cab206a2)

Coordinator-only re-review of the `develop` merge into `CBRD-28464` (`a7cc101379e837b0be3ecda3121527ad6f2bbaeb`). Full specialist coverage of the original 4 hunks stands in [../code-review-pr8850-647a0db/coverage.md](../code-review-pr8850-647a0db/coverage.md) and [../code-review-pr8850-b12b92e/coverage.md](../code-review-pr8850-b12b92e/coverage.md).

| Path / invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/communication/network_sr.c` (`net_server_active_workers`, `1227-1239`) | coordinator | L2–L3: hunk unchanged vs `b12b92e33c`; interaction with `must_defer_close_for_eager_receiver` (`connection_worker.cpp:1173-1189`) traced across `<=0`, `>0`, and shutdown | no defect | none |
| `src/connection/connection_support.cpp` (`css_conn_entry::end_working_task`, `3046-3051`) | coordinator | L2–L3: hunk unchanged; `init_working_task ()` call sites grepped (`connection_sr.c:265` only) | no defect | none |
| `src/connection/server_support.c` (`css_server_task::execute`, `2314-2335`) | coordinator | L2–L3: hunk unchanged; `css_eager_receive_loop` (`2415-2474`) and `connection_worker.cpp` (`567-644`, `2545-2659`) verified not to decrement `working_task_count` | no defect | none |
| `src/transaction/log_manager.c` (`cdc_make_loginfo`, `19643-19704`) | coordinator | L3: `#9405` conflict resolution checked; `cdc_session_lock ()` precedes `CONN_OPEN` check, preserving lock-held contract for all 3 callers in `network_interface_sr.cpp:14192,14208,14232` | no defect | none |
| Cross-domain: `cubrid-static-check` (`6a31cab206..a7cc101379`) | coordinator | Executed `cubrid-static-check` with `compile_commands.json`: 0 cppcheck, 0 clang-tidy, 0 CPD, 0 lizard flags | pass | none |
| CI & failure triage (`8850 @ a7cc101379e8`) | coordinator | `gh pr checks 8850` + `cubrid-tc-health pr 8850 --head a7cc101379e8`: 2 `test_shell` failures (`apis_1125`, `_06_partition_extend`) both `[flaky]`, `신규의심=0` | PR-unrelated | none |

## Not applicable
- **Storage I/O / Recovery / HA:** No WAL, page buffer, vacuum, or replication protocol changes (`log_manager.c` change is strictly a CDC consumer loop connection-status exit).

## Not run
- Local engine rebuild and local TC execution (skipped: the 4 PR hunks are byte-identical to `b12b92e33cd5`, CI `build (debug)`/`build (release)`/`test_medium`/`test_sql`/`test_sql_by_cci` passed at `a7cc101379e8`, and `cubrid-static-check` passed with 0 findings).
