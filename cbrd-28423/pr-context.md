# CBRD-28423 PR draft context

- Ticket: CBRD-28423 (`Confirmed`, Minor) — https://jira.cubrid.org/browse/CBRD-28423
- Source: `CUBRID/cubrid` branch `CBRD-28423`, `SOURCE_COMMIT` `5984dc681946bd09dba894f65228a6e715182883` (base merge-base `ef1c2b9b92` on `origin/develop`)
- Source push routing: `vk` (`github.com/vimkim/cubrid`), branch `CBRD-28423` (`branch.CBRD-28423.pushRemote = vk`)
- Remote head at prep: branch `CBRD-28423` does not exist on `vk` yet
- Target: `CUBRID/cubrid`, base `develop`. Operation: `create` (`--draft --assignee vimkim`)
- Proposed title: `[CBRD-28423] Read vacuum keep pageid before log flush in backup`
- Docs paths: task branch `docs/cbrd-28423-pr`, integration branch `main`, `cbrd-28423/pr-body.md`, `cbrd-28423/pr-context.md`
- Private Shell TC repo branch: `CBRD-28423` at `dbf8dd2ede607379584c12fd02a246992701d770` (`shell/_06_issues/_26_2h/cbrd_28423/cases/cbrd_28423.sh`), to be cherry-picked to `tc/pr-<N>` after `TC Branch Sync` opens the TC PR; default reviewer `hornetmj`.
- Empty public SQL/Medium TC repo: `CUBRID/cubrid-testcases` (`sql/`, `medium/` intentionally omitted per waterfall assignment rule).
- Authorization: standing autonomous authorization (`cubrid-vimkim.md` + `confirmed-issue-flow implement CBRD-28423` in session): push `vk CBRD-28423`, open Draft PR with `--assignee vimkim`, transition JIRA `Confirmed -> Analysis` (`Start Analysis`), sync `tc/pr-<N>` in `cubrid-testcases-private-ex`, request `hornetmj` on changed TC PR, and launch `cubrid-pr-flow start`.

## Verification evidence

- Unit tests (`ctest --test-dir build_unit_debug --no-tests=error -R test_log_recovery --output-on-failure`):
  - `1/1 Test #1: test_log_recovery ................   Passed    0.12 sec`
- Shell TC (`cbrd_28423.sh` via `cubrid-testkit-run`):
  - Fail-before (`debug_gcc` with FI `500003` active and pre-flush snapshot reverted, attempt `261223-3hfx5k8v`): `NOK` — `restored archives: 1 2 3 4` (archive 0 omitted), `ERROR CODE = -97` (`unable to find log page 1085 in log archives`), `ERROR CODE = -644` (`LOG FATAL ERROR: log_fetch_from_archive`).
  - Pass-after (`debug_gcc`, attempts `261223-qgz0vb9a`, `261223-fifarhg_`, and `261223-v4f9kib_` after splitting FI helper): `3/3 PASS` (all 3 `OK` lines including `[race] backupdb overlapped with vacuum keep_from_log_pageid advance`).
  - Release build (`release_gcc` `RelWithDebInfo`, touched files 0 warnings under `-Werror`, attempts `261223-yvlnoykb`, `261223-x_7r3gmg`): `2/2 PASS`.
  - Regression (`shell/_40_guava/cbrd_28142/cases/cbrd_28142.sh` on `debug_gcc`, attempt `261223-ubml_6l9`): `1/1 PASS`.
- TC rulebook check (`cubrid-tc-rules-check` on `CBRD-28423` `dbf8dd2ede` vs `origin/develop`): `PASS` (`0 error(s), 0 warning(s), 1 checked file`).

## Static check (`cubrid-static-check origin/develop 5984dc6819`)

| Check | New | Time |
| --- | --- | --- |
| cppcheck (high-signal rules) | 0 | 22 s |
| clang-tidy (bugprone-*) | 0 | 8 s |
| Duplicated code (PMD CPD, 100+ tokens) | 0 | 12 s |
| Function complexity (lizard) | 0 | 1 s |

- `logpb_backup`: CCN `107 -> 109` (+2), length `860 -> 868` (+8)
- `vacuum_data_mark_finished`: CCN `23 -> 24` (+1), length `209 -> 216` (+7)
- `vacuum_fi_backup_keep_race_before_mark_finished`: new, CCN `9`, length `52` (below threshold after splitting helper)
- `vacuum_fi_batch_crosses_archive`: new, CCN `11`, length `41`
- `vacuum_fi_next_unvacuumed_blockid`: new, CCN `6`, length `20`
- `vacuum_fi_backup_keep_race_after_flush`: new, CCN `11`, length `47`
- `logpb_backup_resolve_vacuum_first_arv`: new, CCN `3`, length `14`
