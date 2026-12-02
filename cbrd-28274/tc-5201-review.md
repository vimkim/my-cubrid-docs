# Code review: CUBRID/cubrid-testcases-private-ex#5201 (CBRD-28274, release/11.4 shell TC)

**Goal:** review the release/11.4 shell testcase `cbrd_28274`. It kills the server right after partition redistributions of old-representation rows and of deleted rows, then checks what the restart recovers. Check that it targets the same branch as the engine fix [CUBRID/cubrid#8690](https://github.com/CUBRID/cubrid/pull/8690), that it exercises the crash-redo paths from the engine reviews (F1 and P-1/CBRD-28107), that its verdicts tell pass from fail, and that its cleanup and kill timing are sound.

**Main result:** the TC does its job. It targets `release/11.4`, the base of #8690. It covers the F1 shape (`ta`: an old-representation REC_BIGONE row shrinks to a home record), the stay-big variant (`tb`), REMOVE PARTITIONING (`tr`), a control (`tn`), and the P-1 delete-MVCCID redo (`tx`, `ts`). The kill is race-free: all DDL is committed before the kill, and the TC waits for exact states instead of sleeping. Every path ends in a verdict, and cleanup follows the shell rulebook. The three CI-stability points vimkim raised on the first head (`9ff5f1117`) are fixed. No defect was found. One open point is whether the current head still triggers the F1 redo assert on the F1 build `46e71173c` (N-1).

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. GitHub review: `APPROVE` with non-blocking remarks.
- **Follow-up review required:** no. Merge it together with #8690 or after it (N-3).

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#5201](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5201), author hornetmj, base `release/11.4`, OPEN, not draft |
| Head | `765f81ad27a4137732cd2a7414623095a69159fb` |
| Commits | `9ff5f1117` (first version, 11 verdicts), `765f81ad2` (checks before the crash, state waits, rulebook fixes, `tb`/`tn`, 27 verdicts) |
| Merge base | `9011ec21096a3f12fb1659f89756830728b5bef8` |
| Base tip at review | `aa71c2be972f7bef5426568fbbeaf385a7b2e2f7` (`git merge-tree` clean) |
| Engine PR | [CUBRID/cubrid#8690](https://github.com/CUBRID/cubrid/pull/8690), base `release/11.4`, head `182431bea7e7af4b3d6f8d1f16dd7ac68bcda914`, OPEN |
| Changed path | `shell/_06_issues/_26_2h/cbrd_28274/cases/cbrd_28274.sh` (+208) |
| Prior reviews | vimkim COMMENT on 2026-11-27 (old head, 11/11 OK, 3 stability points). swi0110 CHANGES_REQUESTED at `9ff5f1117`, then APPROVED at `765f81ad2`. lht1199 APPROVED at `9ff5f1117` |
| Evidence | draft dir: `evidence.txt`, `pr-history-gql.json` (reviews, comments, PR body edit history) |

## Confirmed findings

None.

## What the TC must catch, and what it checks

| Engine defect ([pr-8690-review.md](pr-8690-review.md), [pr-8690-delta-review.md](pr-8690-delta-review.md)) | TC table | Verdict that catches it |
|---|---|---|
| Base bug: an old-representation row is moved with the wrong layout | `ta`, `tr`, `tb`, `tx` | Before the crash: `select id, v` values (`:143`, `:175`), rows per new partition `2 3` (`:146`), `tr` not in `db_partition` (`:148`), and no `error` in the DDL output (`:141`, `:174`) |
| F1: a rebuilt home record keeps the overflow DELID flag, so `heap_rv_mvcc_redo_insert` asserts (debug) or writes a garbage DELID (release) | `ta` (10 columns dropped, REORGANIZE), `tr` (REMOVE) | Debug: the restart fails, `wait_until 120` on `server status` expires, then `abort_test server_restart.log` (`:192-194`). Release: the row is invisible, so the after-crash `select id, v` fails (`:197`) |
| D-1 variant: the rebuilt row stays REC_BIGONE | `tb` (1 column dropped) | Same as F1 |
| P-1 / CBRD-28107: the redistribute redo logs an uninitialized DELID, so a deleted row comes back | `tx` (old rep, overflow), `ts` (latest rep, small) | After the crash: `3 300 4 400 5 500` by index order and `3 4 5` by heap scan `where v > 0` (`:200-201`) |
| Setup validity | all | `Num_overflowed_recs` = 5 per source partition (`:129`, `:159`), `checkpoint_interval=3600.000 sec` in `paramdump` (`:103`), holder lock visible in `lockdb` before the deletes (`:166`) |
| Physical integrity | all | `checkdb -S` after a clean stop (`:205`) |

**Verdict count.** 1 paramdump + 4 overflow + 1 case-1 error + 4 rows + 3 partitions + 1 `tr` + 1 `tx` overflow + 1 case-2 error + 2 case-2 rows + 4 case-1 after + 4 case-2 after + 1 checkdb = 27. This matches the author's "OK 27 / 27".

**Expected values.** The rows are `(k, 100k)` for k = 1..5 (`:124`). `p0a` is `< 3`, which gives 2 rows, and `p0b` gives 3 (`:117`, `:146`). Case 2 deletes ids 1 and 2 (`:169-170`), so ids 3, 4 and 5 remain. All match.

**Fails before / passes after.** These are the author's results with CTP, debug, release/11.4. On pre-fix `065c452fe` (the #8690 base): NOK 13 / OK 14. Before the crash, the `ta`, `tb` and `tx` values are NULL, the rows split (5, 0), and REMOVE fails with `-1121`. After the restart, the deleted `ts` ids 1 and 2 come back. On the #8690 head `182431bea`: OK 27/27. swi0110 independently ran the first head: NOK 6 on pre-fix 11.4 (release and debug). vimkim's earlier run of the first head on `182431bea` debug: 11/11 OK. The first-head body also recorded that the F1 build `46e71173c` debug "stops in the REDO phase", so the crash path does reach F1.

## Kill and restart timing

- **No race between the kill and the DDL.** Every redistribution runs in an auto-commit `csql` session that has already exited. The kill comes after the before-crash checks, so the committed state is fixed when the server dies.
- **Redo actually runs.** The checkpoint interval is set to 60 min and checked in `paramdump`. Without it, a checkpoint between the DDL and the kill could flush the pages and redo would skip them. The pre-fix run proves redo ran: the `ts` resurrection can only come from redo of the last DDL before the kill.
- **Kill target.** `pgrep -u $(id -u) -xf "cub_server $dbname"` is filtered by `readlink -f /proc/$p/exe` = this `$CUBRID/bin/cub_server`. The TC requires exactly one PID, kills it with `xkill_pid`, and waits on `kill -0` (`:180-186`). This fixes the earlier empty-`$pid` point.
- **Holder.** The fifo-fed `--no-auto-commit` `csql` inserts one row. The TC waits until `lockdb` shows the instance lock on `dba.hold` (`wait_until 60`, else abort) (`:161-167`). This fixes the earlier fixed `sleep 3`. An insert gives the holder an MVCCID, so vacuum cannot remove the rows deleted after it.
- **Restart.** `auto_restart_server=no` is set before the first `cubrid server start`. CTP's `finish` stops `cub_master` after every TC, so in CI the master that reads this value is started by this TC. If a master was already running, `cubrid server start` may fail while the master restarts the server. In that case the TC waits up to 120 s for `server status` to list the server, and aborts with a verdict otherwise (`:192-194`). This fixes the earlier "server_pid is set but recovery is not done" point. The after-crash queries run only after the server is listed.
- **Bounded waits only.** The waits are `wait_until 60/60/120`, and there is no fixed `sleep`. `wait_until` exists in CTP develop `init.sh` since `af69c0039f` (CUBRIDQA-1657, 2026-10-19), and other release/11.4 shell TCs already use it (`itrack_10001`, `bug_bts_15006`).

## Conventions

Compared with `cbrd_28196` and `cbrd_27963` in the same folder on release/11.4, and with the develop rulebook `shell/rules/writing-rules.md`:

- `. $init_path/init.sh`, `init test`, `cubrid_createdb` with 20M/20M volumes in a TC-local directory, and a leftover-database `deletedb < /dev/null` at the start (`:91-96`).
- Settings change only through `change_db_parameter`, which `finish` restores through `restore_all_conf`. `auto_restart_server=no` is set before a kill, as the rule requires.
- The abort path is `write_nok` → `clean_up` → `finish` → `exit 1` (`:48-54`), and there is no `exit` at the normal end. Every `write_nok` gets a file or a message. `check` writes the query, the expected value and the raw csql output to `nok.out`.
- Cleanup: the holder is killed by its PID, fd 7 is closed, the server is stopped, `deletedb < /dev/null` runs, and the work dir and `*.sql`/`*.out`/logs are removed (`:38-46`).
- It is a flow TC with SQL generated in the script and no answer files. That is allowed for a flow TC. The DB name `db28274` is unique.

## Non-blocking remarks

| ID | Kind | Remark |
|---|---|---|
| N-1 | question, detection power | The "restart stops in REDO" result on the F1 build `46e71173c` was measured with the first head `9ff5f1117`. The current head runs about 10 more client commands (before-crash checks, overflow check, `lockdb` poll) between the case-1 redistributions and the kill. F1 is caught only if the `ta`/`tr` target pages are still dirty at the kill, because redo skips a page whose LSA is already past the record. The `ts` resurrection on pre-fix shows that redo ran for the last DDL, but not for `ta`. One run of the current head on `46e71173c` debug would confirm that F1 is still caught. Not run here. |
| N-2 | optional coverage | COALESCE (HASH) is not in the crash test. It shares `redistribute_partition_data` with REORGANIZE, and the SQL TC covers it without a crash, so this is optional. |
| N-3 | merge order | On release/11.4 without #8690, this TC is NOK 13. Merge it with #8690 or after it. |

## Checks performed

- Fetched `pull/5201/head` into `/home/vimkim/gh/cubrid-testcases-private-ex/develop`. The head matches. Read the script in full at head. `git merge-tree` against `origin/release/11.4` is clean.
- Confirmed with `gh pr view 8690` that #8690 targets `release/11.4`.
- Read the CTP develop `init.sh` (GitHub GET): `wait_until`, `xkill_pid`, `write_nok` (file and message branches), `change_db_parameter`, `finish` → `restore_all_conf`.
- Read the develop shell rulebook items for waits, kills, `auto_restart_server`, abort paths, `/dev/null` stdin and cleanup.
- Read the review history (reviews, comments, PR body edits). Every swi0110 P1/P2 item and every vimkim stability point maps to code at head.
- `gh pr checks 5201`: no checks. #8690 CircleCI build/sql/medium pass. Shell tests are not run there, so no CI evidence exists for this TC.

## Limitations

- Nothing was built or run. The pre-fix NOK 13 and fixed OK 27 results are the author's. The F1-build detection at the current head is inferred, not measured (N-1).
- The redo page-skip reasoning in N-1 is from general CUBRID recovery behaviour. I did not check 11.4 page-flush daemon timing.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```
판정: Approve (병합을 막을 결함 없음)

주요 발견
- base가 #8690과 같은 release/11.4이고, 엔진 리뷰에서 나온 비정상 종료 후 REDO 경로를 모두 겨냥합니다: `ta`(F1 모양, overflow → home), `tb`(overflow 유지), `tr`(REMOVE PARTITIONING), `tn`(대조), `tx`·`ts`(삭제 행 DELID, CBRD-28107).
- kill은 모든 DDL이 커밋된 뒤라 경쟁이 없고, holder는 `lockdb`, kill은 PID 하나 + `kill -0`, 재시작은 `server status`를 `wait_until`로 기다립니다. 고정 sleep이 없습니다. 첫 head에 남겼던 안정성 의견 3가지(holder 동기화, 빈 `$pid`, 재시작 대기)가 모두 반영되었습니다.
- verdict 27개 모두 기대값이 맞고(p0a/p0b = 2/3, 삭제 뒤 3·4·5), 모든 경로가 verdict로 끝나며 abort 경로·정리·`change_db_parameter` 복원이 룰북대로입니다.

비차단 의견
- `46e71173c`(F1이 남은 판) debug에서 "REDO에서 중단"은 첫 head(9ff5f1117) 기준 결과입니다. 지금 head는 case 1 재분배와 kill 사이에 확인 질의가 10개쯤 늘어, 그 사이 `ta`·`tr` 대상 페이지가 디스크에 쓰이면 REDO가 건너뛰어 F1을 못 볼 수 있습니다. 지금 head를 `46e71173c` debug에서 한 번 돌려 여전히 재시작이 실패하는지 확인해 주시면 좋겠습니다.
- COALESCE(HASH)는 비정상 종료 시험에 없습니다. REORGANIZE와 같은 `redistribute_partition_data`를 타고 SQL TC가 덮으므로 선택 사항입니다.
- #8690 없이는 NOK이므로 #8690과 함께 또는 그 뒤에 병합해 주세요.

검증
- 스크립트 전체, CTP develop `init.sh`의 `wait_until`·`xkill_pid`·`write_nok`·`finish`, 셸 룰북 해당 항목, release/11.4와 merge-tree 충돌 없음 확인.

한계
- 직접 빌드·실행하지 않았습니다. 수정 전 NOK 13 / 수정 후 OK 27은 작성자 실행 결과를 따랐습니다.
```

**Inline comments:** none.
