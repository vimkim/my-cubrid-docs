# Reviewer report: 8806 + 5234 delta

Role: combined Systems / Concurrency / HA, read-only. Nothing was built or run. No repo was edited, no worktree created, no agent spawned. The only network use was two read-only `gh pr view` calls (bodies and head SHAs).
Evidence ceiling: levels 2-3 (pinned source locations and path arguments). Nothing reaches level 4 or 5, because execution was not allowed.

## Pinned identity

| Unit | Repo / PR | Base | New head | Previously approved head | Author commit(s) since review |
|---|---|---|---|---|---|
| 1 | CUBRID/cubrid #8806 (CBRD-27779) | `6ec6ac955c53ef60bc93dac01907b5c3b8285a99` (= merge-base) | `203add6c17c37275cd43685ef6a9e9fb13a70cb3` | `fb557da3ba60de45b58df9565d74a1620171992a` (base `fe55e3d2ee`) | `74e3d66203f7f846eddc6b691802a65765536ec1`. The rest are develop merges. |
| 2 | CUBRID/cubrid-testcases-private-ex #5234 | `b5658520dcbb0bceba61d2b034432a41b043c96f` (= merge-base) | `36478ffb132e53f32eda64477b70e4934a091efe` | `2a6aaa72579bfa0b1bf5ea9996787f24a1d7bb3f` (base `ee7df44e69`) | `0cefe4c3bd3470e35de5fa1fa0a017c983734db5`. `36478ffb13` is a develop merge. |

I checked these SHAs:
- GitHub `headRefOid` for both PRs equals the new heads above.
- `git diff 6ec6ac95 203add6c1` reproduces the run directory's `diff.patch` byte for byte.
- `git diff fe55e3d2 fb557da3` reproduces `old-reviewed.patch` byte for byte.
- For unit 2, `git diff b5658520 36478ffb13` is two added files: +147 for the `.sh` and +192 for `test.c`.

## Inspected paths and commands (key outputs inline)

Run directories: `/home/vimkim/.local/state/cubrid-code-review/runs/cubrid-8806-203add6c17c3` and `.../private-ex-5234-36478ffb132e`. Object source: `/home/vimkim/gh/cb/develop`. Scratch copies are under the session scratchpad.

Unit 1:
- Normalised diff (without `index` and `@@` lines) of `old-reviewed.patch` against `diff.patch`. The only differing lines are the three-line comment, which became four lines:
  - old: `every writer of nxio_lsa and of the archive numbers holds LOG_CS in write mode`
  - new: `the archive numbers change only under LOG_CS in write mode. nxio_lsa is atomic and only moves forward, and in HA mode a flush sets it while it holds LOG_CS in read mode, so it may grow after it is read here.`
  - Every code hunk is identical: the `at_end` out-parameter, the `LSA_LE` bound, the `*at_end = LSA_EQ` line, the reads moved under `LOG_CS_ENTER_READ_MODE`, and the early return in `cdc_validate_lsa`.
- `git show 74e3d662` touches only that comment in `src/transaction/log_manager.c`.
- `git grep set_nxio_lsa` at head finds six store sites, the same six as the reviewed head:
  - `log_page_buffer.c:741` (`logpb_finalize_pool`, NULL)
  - `:2621` (`logpb_fetch_start_append_page`)
  - `:2673` (`logpb_fetch_start_append_page_new`)
  - `:3911` (after `fileio_synchronize`, to `append_lsa`)
  - `:3924` (partial record, to `append.prev_lsa`)
  - `:3931` (to `append_lsa`)
- `git grep -n -E 'LOG_CS_DEMOTE|LOG_CS_PROMOTE'` finds exactly one pair: demote at `log_page_buffer.c:3598`, promote at `:4038`.
  - The `if` guard at `:3595` and `:3983` is `!HA_DISABLED () && !writer_info->skip_flush`.
  - `grep skip_flush` finds the field in `log_writer.h:167`, initialised to `false` in `log_writer.h:186`, and no assignment anywhere else in `src/`. So the guard is equivalent to "HA enabled".
  - The stores at `:3911`, `:3924` and `:3931` lie between `:3598` and `:4038`.
  - `logpb_flush_all_append_pages` asserts `LOG_CS_OWN_WRITE_MODE` at entry (`:3383`) and demotes only under that guard.
- Writers of the archive numbers, using a grep for `nxarv_num` and `last_deleted_arv_num` assignments:
  - `nxarv_num++` in `logpb_archive_active_log` (`:6157`, asserts write mode at `:5977`). It is called from `logpb_next_append_page` (`:2749`), not from the demoted flush section.
  - `last_deleted_arv_num` at `:6513` (inside `logpb_remove_archive_logs_exceed_limit`, which does a plain `LOG_CS_ENTER` at `:6340`) and `:6735` (inside the `logpb_remove_archive_logs` path, assert at `:6591`).
  - Other writers are boot or recovery only: `log_recovery.c:5870/6100` and `log_manager.c:1315`.
- Develop effect, as the net diff `fb557da3..203add6c` for the relevant functions:
  - `logpb_flush_all_append_pages`, `logpb_end_append`, `logpb_start_append`, `logpb_next_append_page`, `logpb_append_next_record`, `logpb_flush_pages_direct` and `logpb_is_page_in_archive` all diff empty.
  - `log_append.cpp`, `log_append.hpp` and `log_lsa.hpp` are unchanged. The `src/` diff contains no added or removed `nxio_lsa`, `set_nxio`, `DEMOTE` or `PROMOTE` lines other than the PR's own comment.
  - `log_page_buffer.c` changed only in backup, restore, checkpoint and bestspace code.
- CDC functions, diffed between `fe55e3d2` and `6ec6ac95`:
  - `cdc_validate_lsa` is unchanged.
  - `cdc_check_lsa_range` gained one branch from `38c177dc`: `if (log_Gl.archive.vdes != NULL_VOLDES && log_Gl.archive.hdr.arv_num == begin)`, which takes `first_lsa` from the cached archive header instead of mounting it again.
  - `cdc_set_extraction_lsa (lsa, resumes)`, `cdc_keep_lsa_of`, `cdc_rebuild_pending_dml_logs`, `dml_pending_lsa` and `pending_rebuild_*` are new, also from `38c177dc`.
  - `cdc_loginfo_producer_execute` gained the rebuild block.
- Producer guard at head (`log_manager.c:12025-12027`): `nxio_lsa = log_Gl.append.get_nxio_lsa (); ... if (LSA_ISNULL (next_extraction_lsa) || LSA_GE (next_extraction_lsa, nxio_lsa)) { ... sleep (1); continue; }`.
  - This guard precedes the `is_reset_process_lsa` block, the rebuild call and `cdc_log_extract`.
  - `cdc_rebuild_pending_dml_logs` loops `while (... LSA_LT (&lsa, to_lsa))`, a strict bound, and follows `forw_lsa`.
- `is_reset_process_lsa` is set at `log_manager.c:17436`, `:17969` and `:18018`, the same three sites as the reviewed head.
- Caller `network_interface_sr.cpp:13738` (`scdc_get_loginfo_metadata`) is the only caller of `cdc_validate_lsa`. It runs only when `cdc_Gl.consumer.next_lsa` is NULL, and is followed by `cdc_set_extraction_lsa (&start_lsa, true)`, `cdc_update_arv_num_to_keep` and `cdc_reinitialize_queue`.
- CBRD-28286 (`d3a6f5d8`) touches only `vacuum.c`, `boot_sr.c` and a new `log_stop_checkpoint_daemon` in `log_manager.c`/`.h`. I found no reference to CDC range checks or `nxio_lsa` in it.
- `gh pr view 8806 --json body,headRefOid,updatedAt`: head `203add6c`. The body's Implementation section still contains the sentence "이 값들을 바꾸는 곳은 모두 LOG_CS write를 잡으므로 ..." ("every place that changes these values holds LOG_CS write").

Unit 2:
- `git log --no-merges --name-status b5658520..36478ffb`: `0cefe4c3` records `R098` for `cbrd_27779.sh` and `R100` for `test.c`, from `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/cases/` to `shell/_40_guava/cbrd_27779/cases/`.
- Blob compare: `test.c` is `fee98920083c` in both the old and new location. For the `.sh`, `git diff --no-index` old against new shows exactly three changes:
  1. The blank line 2 after the shebang is removed.
  2. `hostip=$(hostname -I | awk '{print $1}')` becomes `hostip=localhost`.
  3. `rm -f ${db_name}_cubridlog_*.err csql.err` is added to `cleanup()`.
- `git ls-tree -r --name-only 36478ffb | grep -i 27779` finds only the two `_40_guava` files. `git grep -i 27779` finds no reference in `shell/config/*.conf` (excluded lists) or any index file. The old `_37_elderberry` path has no leftovers.
- Layout and mode match a neighbour: `shell/_40_guava/cbrd_25728/cases/cbrd_25728.sh` is mode 100644 in the same `<name>/cases/<name>.sh` layout, with no answer file. This TC uses `write_ok` and `write_nok`, so it has no answer file to move.
- Rules read at `36478ffb`: `shell/AGENTS.md` and `shell/rules/writing-rules.md`. The rules file is byte-identical between base and head. The rules I applied:
  - "Make line 1 of the script `#!/bin/bash`, and start a description block on line 2".
  - "Use `localhost` when the TC needs no particular address".
  - "Create temporary files ... in `cases/` ... and remove them at cleanup".
  - The place rule for Fix and Planned Version directories.
- `bash -n` on the head `.sh`: rc 0. `shellcheck -S warning` reports only SC2154, SC2209 and SC2164 for `init_path`, `file=test` and `cd`, all in lines this delta did not touch.
- Client log naming at `src/api/cubrid_log.c:127` (`g_trace_log_base = "."`) and `:301`. The format is `"%s%c%s_cubridlog_%s.err"` with the base directory, a path separator, `g_dbname` and a timestamp. So `./db27779_cubridlog_YYYYMMDD_HHMM.err` is matched by `${db_name}_cubridlog_*.err`.
- `localhost` precedent at `b5658520`: `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_26939/cases/cbrd_26939.sh:263,297` runs the CDC client with `localhost`. `cbrd_27026.c:35` calls `cubrid_log_connect_server ("localhost", port, db, "dba", "")` as its control case and expects rc 0. `cbrd_27022/test.c:33` defaults to `localhost`.
- `git diff fb557da3 203add6c -- src/api/`: `cubrid_log.h` is unchanged. `cubrid_log.c` changed only by adding a reply-wait margin for the extraction request: `max(1, g_extraction_timeout)*1000 + 1000` ms instead of `g_extraction_timeout*1000`.
- `gh pr view 5234`: head `36478ffb`, state open, `statusCheckRollup` is empty. The PR body says that after the review changes the author ran the TC once at TC `0cefe4c3b` against engine `74e3d6620` on an optdebug build, with case1 to case3 all OK.

## Unit 1: CUBRID/cubrid #8806

### Delta summary
The only change to the PR's own content is one comment in `cdc_check_lsa_range`. The author commit is `74e3d662`. The code hunks, function signatures and the doc block are byte-identical to the approved head. The rest of the head-to-head difference is develop merges (11 commits, base moved from `fe55e3d2` to `6ec6ac95`).

### Safety facts (evidence level)

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| F1 | The new comment is factually correct at head. The archive numbers are written only under LOG_CS write mode. `nxio_lsa` is a `LOG_LSA_ATOMIC` (`log_lsa.hpp`, whole 64-bit word, `static_assert`s) written only through `set_nxio_lsa`. It is non-decreasing while the server runs. With HA on, the three runtime stores sit between `LOG_CS_DEMOTE` (`:3598`) and `LOG_CS_PROMOTE` (`:4038`), so they run with LOG_CS in read mode. A CDC reader that holds LOG_CS in read mode can therefore see `nxio_lsa` grow after it loads it. | Source locations listed above. | 3 |
| F2 | "Only moves forward" holds at runtime. The backward or reset sites (`logpb_finalize_pool` NULL, `logpb_fetch_start_append_page(_new)`) are reached only from boot, create, recovery, `logpb_find_header_parameters` (page-size change), `logpb_rename_all_volumes_files` and `log_recovery.c:920,6174`. The `git grep` shows no steady-state caller. | `git grep` at head. | 2-3 |
| F3 | Why the reader's staleness is safe in HA mode. The reader loads `N1`; a concurrent flush stores `N2 > N1` only after the active-log `fileio_synchronize` (the store at `:3911` follows it). A start LSA of `N1` is a record boundary, and every record in `[N1, N2)` is already durable when the producer reads it. The producer's `LSA_GE (next_extraction_lsa, nxio_lsa)` guard re-reads `nxio_lsa` itself. The accepted range is only ever conservative. | `log_page_buffer.c:3911`, `log_manager.c:12027`. | 3 |
| F4 | The new `cdc_validate_lsa` comment ("does not read a record at next_extraction_lsa while LSA_GE (next_extraction_lsa, nxio_lsa) holds") is still true at head despite the develop merges. The guard sits before the reset block, the new `cdc_rebuild_pending_dml_logs` call and `cdc_log_extract`. The rebuild reads `[from, to)` with a strict `<` and never reads a record at `to`, and it fires only after the guard passes, so every page it reads is below `nxio_lsa`. | `log_manager.c:12025-12127`, `:13953-13995`. | 3 |
| F5 | A reconnect at the end LSA after a restart works with the CBRD-26939 resume logic. `cdc_set_extraction_lsa (L, true)` sets `pending_rebuild_to_lsa = L` and, if a kept archive is named in the header, `pending_rebuild_from_lsa = kept_from`. The producer starts only once `nxio_lsa > L`, then rebuilds `[kept_from, L)` and extracts from `L`. `L` is a record boundary, so the last record before it has `forw_lsa == L` and the rebuild stops there. | `log_manager.c:17338-17375`, `:12056-12066`. | 3 |
| F6 | The develop branch added to `cdc_check_lsa_range` (`log_Gl.archive.hdr.arv_num == begin`) depends on `begin`. The PR now reads `begin` under LOG_CS read mode, where `last_deleted_arv_num` and `nxarv_num` are stable, so the comparison against `log_Gl.archive` is consistent. The reorder helps the new branch. | `log_manager.c:17075-17112`. | 3 |
| F7 | Initialisation and compile variants. `*at_end = false` is set before the first possible return, and the caller initialises `at_end = false` too. `begin`, `end` and `num_arvs` are assigned before use under LOG_CS. No lock-order change: LOG_CS read, then LOG_ARCHIVE_CS. No new error-exit path. | `diff.patch` and `log_manager.c:17048-17168`. | 2-3 |

### HA role
Not applicable to the change itself. `cdc_check_lsa_range` is a `static` CDC-only validator. No log record, replication item or protocol field changed. The copylogdb and applylogdb path in `log_writer.c` reads `nxio_lsa` separately, and the delta changed none of those reads. The comment's HA statement matches the actual demote path in `logpb_flush_all_append_pages`, which exists so that log-writer threads can be woken up (flush logic in `log_page_buffer.c`, `:3595-3640`, `:3983-4038`).

### Candidate findings (contract fields)
None confirmed (P0-P2: none).

Informational note N1 (P3, documentation only, not a code defect):
- Location: the PR description (not the code), Korean Implementation section, `nxio_lsa와 아카이브 번호(...)를 LOG_CS를 잡은 뒤에 읽습니다. 이 값들을 바꾸는 곳은 모두 LOG_CS write를 잡으므로 ...`.
- Claim: all writers of `nxio_lsa` hold LOG_CS write mode.
- Why it is wrong: that is the claim 74e3d662 removed from the code comment. The sentence is false for `nxio_lsa` when HA is enabled (stores at `log_page_buffer.c:3911/3924/3931` run in read mode).
- Impact: none on behaviour. A squash commit body copied from the PR text would repeat a wrong statement.
- Suggested fix: edit the sentence to "the archive numbers change only under LOG_CS write mode; nxio_lsa is atomic and only moves forward".
- Evidence level 2 for the PR text. It is also true at the previous approval, where it was O1.

### Cleared risks
1. The PR's code hunks are unchanged from the approved head. Evidence: normalised diff, level 3.
2. The comment is factually accurate (F1, F2). The earlier O1 finding in my previous report is resolved in code.
3. No develop change touches the nxio_lsa writers, the demote and promote pair, the archive-number writers, or `cdc_validate_lsa`. All are identical or have no added or removed relevant lines.
4. The CBRD-26939 changes do not invalidate the PR's design (F4, F5, F6).
5. CBRD-28286 is a shutdown-order change and is unrelated.

### Unresolved questions or unproven facts
- Nothing was executed. The gdb probe of the forced `at_end` branch was at level 4 on `fb557da3`. It has not been re-run on `203add6c` with the CBRD-26939 rebuild path merged. I rate this a low risk, because F4 and F5 argue from source that the guard precedes every new code path, and the delta since the probe is a comment plus merges that did not touch this path. The cheapest decisive check, if wanted: build the head debug install and repeat the probe, which needs a coordinator and a build.
- The earlier note about the pre-existing continuation-only-page record walk and CBRD-28498 stays out of scope.

## Unit 2: cubrid-testcases-private-ex #5234

### Delta summary
`0cefe4c3` makes four changes:
1. It moves the TC from `shell/_37_elderberry/cbrd_23842_cdc/bug/cbrd_27779/` to `shell/_40_guava/cbrd_27779/` (git sees R098 and R100).
2. It sets `hostip=localhost`.
3. It adds `rm -f ${db_name}_cubridlog_*.err csql.err` to `cleanup()`.
4. It removes the blank line between the shebang and the description block.

These address my earlier findings T1 (placement), T2 (`hostname -I`), T4 (client error log left behind) and the shebang part of T6.

### Safety facts (evidence level)

| # | Safety fact | Evidence | Level |
|---|---|---|---|
| G1 | The move is consistent. Only two files exist under the new path. Nothing is left under the old path at head. There is no answer file, because the TC uses `write_ok` and `write_nok`. `shell/config` holds only excluded lists and has no reference to 27779. The layout matches the rule `<name>/cases/<name>.sh` and a neighbour in `_40_guava`. | `git ls-tree`, `git grep`, rules text. | 2 |
| G2 | `localhost` is correct. The CDC client connects through `css_connect_to_log_server`, then `css_tcp_client_open_with_timeout (host, port, timeout)`. Other CDC TCs on the same base already connect with `localhost`, including a control case with the real port that expects rc 0 (`cbrd_27026.c`). The rule at `writing-rules.md:78` asks for `localhost`. | Source plus precedent TCs. | 2-3 |
| G3 | The new cleanup removes only files this TC makes. `${db_name}_cubridlog_*.err` matches the client's own error log name (`<db>_cubridlog_<timestamp>.err` in `.`, which is `cases/` at runtime), and `db27779` is private to this TC. `csql.err` is the csql error log in the TC's working directory. The committed files of the TC are only `cbrd_27779.sh` and `test.c`, so neither pattern can match a committed file. The existing `rm -rf $db_name $file` is unchanged and `$file` is the binary `test`, not `test.c`. | Source plus `git ls-tree`. | 2-3 |
| G4 | Compliance of the changed lines: line 1 is `#!/bin/bash` and the description block starts on line 2 (`cat -A` of the head shows `#!/bin/bash$` then `:<<'DESCRIPTION'$`). `localhost` follows the host rule. The cleanup follows the temp-file rule. `bash -n` rc 0. | `bash -n`, rules text. | 2 |
| G5 | The client library change in `cubrid_log.c` (longer reply wait for the extraction request) cannot break `test.c`. `cubrid_log.h` is unchanged, and the TC accepts rc 0, 1 and -6 in case1. | `git diff`. | 2 |

### Does the test still exercise the engine fix?
No, and this is unchanged since I approved it. The TC does not fail without #8806. Its own DESCRIPTION block and the PR body say so: after the first disclosed T3, the PR body reports 0 of 10 failures on both base and head for an in-process reconnect, and gives the reason (the server writes `LOG_DUMMY_HA_SERVER_STATE` about every second, and `cubrid_log_finalize()` takes at least 1 s). It is a regression guard for neighbouring behaviour: case2 catches over-acceptance beyond the end, case1 and case3 catch over-rejection, crashes, and lost or duplicated items after reconnect. The discriminating scenario (reconnect while backup holds LOG_CS) is deferred to the CBRD-28457 TC. `shell/AGENTS.md` asks for a bug-fix TC to fail on a build without the fix. This is a disclosed deviation that the delta did not change.

### Candidate findings
None confirmed.

Informational notes (not blocking, all P3 or lower):
- N2: the bare `exit` on the compile-failure abort path (`.sh` line 79 at old numbering). The rules ask for `exit 1`. CTP ignores the exit code. This is the unchanged T6, not part of the delta.
- N3: the variable is still named `hostip` but now holds `localhost`. This is cosmetic.
- N4: the author's post-change local run used engine `74e3d6620` (optdebug, one run), not `203add6c`. The PR statuses for #5234 are empty. The engine PR body says CI at `203add6c` passed the new TC (not in the failure list, `test_shell` shows only `cbrd_27287`). I did not verify CI.

### Cleared risks
- No leftover or duplicate of the TC in `_37_elderberry` at head.
- No answer, expected or list file needs updating for the move.
- The TC content (`test.c` blob `fee98920083c`) is identical to the approved version, so my earlier checks of the LSA arithmetic and API usage still hold.
- Cleanup cannot delete committed files.

### Unresolved questions
- The Jira placement fields (type, Fix Version and Planned Version for CBRD-27779) were not re-read. The move relies on my previous check: a Sub-task with Planned Version `guava` and no Fix Version. If a Fix Version has since been set to another code-name version, the rule would point elsewhere. I could not check Jira from this session.
- No run of TC head with engine head. A cheap decisive check would be one focused native shell run of `shell/_40_guava/cbrd_27779` on the head debug install (the `cubrid-test-shell-run` skill).

## Recommended verdict per PR

- CUBRID/cubrid #8806 at `203add6c17c3`: **no-confirmed-findings**. The delta is a correct comment change plus develop merges that do not affect the PR logic. The one residual item is the PR description still carrying the old "every writer holds LOG_CS write" sentence (N1, P3, documentation only). No material unverified risk blocks APPROVE. The only unrun check is a re-probe of the `at_end` branch on the merged head, which I rate as low risk by source argument (F4, F5).
- CUBRID/cubrid-testcases-private-ex #5234 at `36478ffb132e`: **no-confirmed-findings**. The move to `_40_guava`, `localhost`, the cleanup and the shebang fix are consistent and rule-compliant. No unverified risk blocks APPROVE. The known non-discriminating nature of the TC is unchanged and disclosed.

Both PRs can keep their APPROVE. N1 is worth a one-line edit of the PR body before squash, but I would not hold the approval for it.

## Budget status
Coverage: complete for the assigned delta and directly affected callers (about 20 minutes of work). Everything is evidence level 2-3 because execution was not allowed. No candidate defects were found, so there were no repros to attempt. No reviewer evidence files were created.

