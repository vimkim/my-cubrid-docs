# Code review: CUBRID/cubrid-testcases-private-ex#4913 (CBRD-26086, shell TC)

**Goal:** review the shell testcase `cbrd_26086` for the engine change [CUBRID/cubrid#8539](https://github.com/CUBRID/cubrid/pull/8539). Server start and stop must remove temporary volume files that a crash left behind a gap in their numbers, and keep other `{dbname}_t{N}` files. Check that the TC builds a real gap that the old engine leaves behind, that it checks unrelated `_t{N}` files survive, how it simulates the crash, whether its verdicts discriminate, and how it cleans up.

**Main result:** the TC does its job. Cases 1 and 3 build a real gap (two temp volumes, `kill -9`, delete only `_t32766`). On the base engine, the name walk stops at the missing `_t32766` and leaves `_t32765`, so each case gives 3 NOK. On the #8539 code, `_t32765` has a temp-volume header of this database and is removed. Case 4 covers exactly the earlier engine-review finding F1 (a header-less file of another database being formatted) and SS-2 (a link to the own active log). Case 2 covers a formatted permanent volume named `_t500`. Every start is checked, the crash wait is bounded, and all files are cleaned up even on a pre-fix engine. The engine PR's own diff has not changed since the author's measured head `7f73ec12d3a9`. The current head `b0863030f7` only merges `develop`. I found no defect. There are three non-blocking remarks.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. GitHub review: `APPROVE` with non-blocking remarks.
- **Follow-up review required:** no. A new review is needed only if the TC changes or the engine PR changes its removal rule again.

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#4913](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4913), author `app/cubrid-tc-sync-bot` (TC branch `tc/pr-8539`), base `develop` |
| Head | `0785e219c1fdddc45db71bbca3529446142a8114` (merges develop `5cbe997e2635` into the TC branch) |
| Merge base with develop | `5cbe997e26356c3a92dfa6865ecfb45f24ff9df0`. develop tip at review is `0c6a7c045466`. develop has no other `cbrd_26086` path. |
| Changed paths | `shell/_06_issues/_26_1h/cbrd_26086/cases/cbrd_26086.sh` (+182, new) |
| TC commit the author measured | `c1a2947e811d`. `git diff c1a2947e811d 0785e219c1fd -- shell/_06_issues/_26_1h/cbrd_26086` is empty. |
| Engine PR | [CUBRID/cubrid#8539](https://github.com/CUBRID/cubrid/pull/8539), base `develop`, head `b0863030f71b165e54d293d90cb8924f7515455f` |
| Engine head the author measured | `7f73ec12d3a9`. The PR's own diff (`435b0b70059a..7f73ec12d3a9` and `7249e2e4b4f4..b0863030f71b`) has the same +/- lines in the same 5 files. The head only adds a develop merge (evidence: `evidence-engine-head-delta.txt` in the draft dir). |
| Branch target | TC `develop` = engine `develop`. This matches. |

## Confirmed findings

None.

## Non-blocking remarks

| ID | Kind | Location | Remark |
|---|---|---|---|
| N-1 | nit, setup order | `cbrd_26086.sh:172-175` | `mkdir -p ${tv_dir}` on line 172 has no effect, because `new_db` runs `rm -rf ${tv_dir}` before `createdb` and the server start. So the server in `new_db` boots with a `temp_volume_path` that does not exist. `opendir` fails with `ENOENT`, and `boot_remove_temp_volumes` takes the fallback path (an error notification, then `lstat` of 32766 names). The verdict does not change, because line 175 creates the directory before `gap_case`. But Case 3's setup start goes through an error path that the test does not intend. Fix: remove line 172 and create `${tv_dir}` in `new_db` right after the `rm -rf`, before `createdb`. |
| N-2 | coverage | Case 4 (`:151-167`) | The new rule has two halves. A header-less file is kept outside the crash run, and Case 4 checks this. A header-less file inside the run (from `temp_last_volid` or 32766 down, while the files follow) is removed, and no case checks this. This half handles a temp volume whose format was interrupted by a crash. A future change that never removes header-less files would still pass this TC. One more sub-case closes the gap: after `crash_server`, write a zero-filled `${db_name}_t32766` (header-less, in the run). After `start_server`, expect it gone. Both the base and the fixed engine pass this sub-case, so it is a regression guard, not a bug reproducer. |
| N-3 | PR text | PR body table, "수정 전" column | The table says Cases 1 and 3 are NOK on the pre-fix engine, but the "실측" section only reports runs on the fixed build. My source check agrees with the claim. The base `boot_remove_unknown_temp_volumes` walks down from 32766 and stops at the missing `_t32766`. Base `boot_dbparm_save_volume` keeps temp volumes in memory only, so after `kill -9` the stored `temp_nvols` is 0, and `boot_remove_all_temp_volumes` returns early. `_t32765` therefore survives the restart. The PR text should still say that the pre-fix NOK is derived from source, or include a base-engine run. |

## TC content review

### Does the TC build the bug scenario?

| Step | Code | Base engine (`435b0b70059a`) | #8539 code |
|---|---|---|---|
| `addvoldb -C -t temp` ×2 | `:87-88` | creates `_t32766`, `_t32765` with flushed headers. `disk_format` runs `pgbuf_flush_all` and `dwb_synchronize` for temp volumes too, so `kill -9` does not lose the header. The stored dbparm is unchanged (in memory only). | same |
| setup guard: exactly these two names | `:89-92` | OK | OK |
| `kill -9`, wait until gone | `:93` (`crash_server`) | — | — |
| delete only `_t32766` (the gap) | `:94` | — | — |
| restart, expect no `_t` file | `:95-101` | unknown walk: `_t32766` missing → break; `temp_nvols==0` → return. **`_t32765` left → NOK** | `crash_left_volid` = 32767 (stored `temp_last_volid` NULL, `_t32766` missing). `_t32765` header = own temp volume (`db_creation` matches) → removed → OK |
| re-add two temp volumes | `:102-110` | second add targets `_t32765`, which exists → fails → NOK | OK |
| stop, expect no `_t` file | `:111-117` | stop removes only the tracked `_t32766`, `_t32765` stays → NOK | OK |

Case 3 repeats this with `temp_volume_path` set to a separate directory. Base `boot_make_temp_volume_fullname` uses the same path, so the result is again 3 NOK on base and 3 OK on the fix.

### Unrelated `{dbname}_t{N}` files survive

| Case | File | #8539 rule that keeps it | What breaks if the rule regresses |
|---|---|---|---|
| 2 | permanent data volume `-n db26086_t500 -F <dbdir>` (volid 1, so 500 > `last_volid`, inside the scanned name range) | `disk_read_volume_file_type` → `is_permanent` → return. While the volume is mounted (at shutdown), dev/ino are matched against `disk_Cache`, and the file is not reopened. | the volume is deleted, so a restart fails (`start_server` NOK) and `checkdb -S` fails |
| 4 | `db26086_t100`, 1 MiB of zeros (stands for another DB's volume during format, earlier finding F1) | no header, and `100 < crash_left_volid` (32767) → kept | on the pre-F1 head `101106d2ee` this file was deleted. That is F1 in [pr8539-review.md](pr8539-review.md). |
| 4 | symlink `db26086_t200 → db26086_lgat` (earlier SS-2) | `lstat` + `!S_ISREG` → return before open | the link is deleted, or `_lgat` is opened and closed again. The TC checks the link with `-L` and checks the log file still exists. It cannot see a released fcntl lock (see Limits). |

Each keep check runs after both `stop`/`start` and `kill -9`/`start`, so both shutdown and restart cleanup are covered. A check is made only if `start_server` succeeded. If the server did not start, the TC writes NOK and does not count an untouched file as "kept". The author showed this with a forced start failure, which produced `NOK 2/15`.

### Crash simulation and verdicts

- `crash_server` (`:47-56`) sends `kill -9` to the `cub_server` of `db26086` only (`ps -u <user>` with the exact db name), then polls once per second, at most 60 times, until both `ps` and `cubrid server status` no longer show the server. On timeout it writes NOK. `auto_restart_server=no` (`:39`) keeps the master from restarting the server. The wait is bounded, and no file is touched until the server is gone.
- `start_server` (`:59-66`) runs `cubrid server status` after `cubrid server start` returns. A failed start is a NOK, so a file can never pass a check just because no cleanup ran.
- `cubrid server stop` waits until the server process exits, and the shutdown cleanup runs before that. The "after stop" `ls` therefore does not race with the cleanup.
- Count: Case 1 has 3, Case 2 has 4, Case 4 has 5, and Case 3 has 3, which gives 15. This matches the author's `OK 15/15`.

### Conventions and cleanup

- `. $init_path/init.sh`, `init test`, `cubrid_createdb`, and `finish` follow the `_26_1h` neighbours (`cbrd_26911`, `cbrd_26059`), each a single `cases/*.sh` with `write_ok`/`write_nok` verdicts. `change_db_parameter` saves `cubrid.conf.org`, and `finish` → `restore_all_conf` restores it. Both `auto_restart_server` and `temp_volume_path` are therefore reverted.
- The DB name `db26086` is unique. The DB lives in `cases/db26086/`, and the temp-path case uses `cases/tv26086/`. No port is used beyond the default master.
- Cleanup does not depend on the engine under test. `new_db` and the end of the TC `rm -rf` the DB directory and `tv26086`, so a `_t32765` left by a pre-fix engine does not leak into later cases or runs. Case 4 deletes `_t100` and `_t200` before the next `deletedb`. `addvol.log` and `checkdb.log` are removed.
- Folder `shell/_06_issues/_26_1h/` exists on develop with 29 other issue TCs.

### Flakiness

Low. Every wait is bounded (60 s after `kill -9`), and the volume sizes are small (20 MB DB, 8 MB volumes). Every file operation happens after a synchronous utility returns. The only timing assumption is that `cubrid server status` lists the server right after `cubrid server start` returns, and `start` returns only after the server has registered with the master. The TC uses Linux-only tools (`ps -u`, `kill -9`, `ln -s`), as `cbrd_26911` does.

## CI evidence

| Target | Status (2026-12-02) |
|---|---|
| TC PR #4913 | no checks reported on `tc/pr-8539` |
| Engine PR #8539 `Check TC PRs` | fail: "TC Merge Gate FAILED — TC changes are not on TC develop yet". The TC is not merged yet, so this is expected. |
| Engine PR #8539 gha-ci run `46866611702` (merge ref `f08c159c3173`) | debug/release build pass, `test_medium` pass. `test_shell`, `test_sql` and `test_sql_by_cci` still pending. This TC's CI result is not available yet. |

## Checks performed

- Read the full TC at the pinned head. Confirmed that the file is unchanged since the author's measured commit `c1a2947e811d`.
- Compared the engine PR's own diff at `7f73ec12d3a9` and at the current head `b0863030f71b`: the same +/- lines. The develop merge brings CBRD-25244 (volume header variable fields) and CBRD-24777 (minimum first-volume size) into the same files, but not into the PR's hunks.
- Read `boot_get_temp_volid_left_by_crash`, `boot_remove_temp_volume_file`, `boot_remove_temp_volumes` and `boot_remove_all_temp_volumes` at `b0863030f71b`, and the base `boot_remove_unknown_temp_volumes`, `boot_remove_all_temp_volumes` and `boot_dbparm_save_volume` at `435b0b70059a`. Used them to derive base-NOK and fix-OK for each check.
- Checked that `disk_format` flushes the temp-volume header (`pgbuf_flush_all` + `dwb_synchronize`), so Case 1 does not depend on `kill -9` timing.
- Checked that `addvoldb -C -t temp` (`ADDVOL_VOLTYPE_S` `'t'`, `util_cs.c`) creates a temporary volume and refuses `-n`/`-F`.
- Read the CTP `init.sh` (`init`, `change_db_parameter`, `finish`, `restore_all_conf`) and the neighbouring TCs.
- Ran `gh pr checks` on both PRs and `gh run view` for the gha-ci run.

## Limitations

- I did not build or run CUBRID, as the brief requires. Base-NOK is derived from source, and fix-OK rests on that plus the author's `OK 15/15` on `7f73ec12d3a9` (debug build).
- The develop merge in `b0863030f71b` changes the volume header layout (CBRD-25244). The PR's own hunks did not change, but no run on the merged head has been recorded yet. The pending gha-ci `test_shell` result will confirm it.
- Case 4 cannot see the SS-2 effect (closing a second descriptor releases this process's fcntl lock on `_lgat`). It checks only that the link and the log file still exist. Seeing the lock would need `/proc/locks`, which is outside a portable shell TC.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```
판정: 승인 (확인된 결함 없음, 비차단 의견 3건)

주요 발견
- Case 1/3이 실제 틈을 만듭니다: temp 볼륨 2개 → kill -9 → `_t32766`만 삭제. 수정 전 엔진은 `boot_remove_unknown_temp_volumes`가 32766에서 바로 멈추고, temp 볼륨은 dbparm에 메모리로만 기록돼 디스크의 `temp_nvols`가 0이라 `_t32765`가 남습니다(케이스당 NOK 3). 수정 후에는 헤더가 이 DB의 temp 볼륨이라 지워집니다.
- Case 4가 이전 엔진 리뷰의 F1(포맷 중인 다른 DB 볼륨 = 헤더 없는 `_t100`)과 SS-2(`_lgat` 링크 `_t200`)를 그대로 지킵니다. Case 2는 permanent 볼륨 `_t500`과 checkdb를 확인합니다.
- 모든 서버 시작을 `cubrid server status`로 확인하고, kill -9 뒤 대기는 60초로 제한되며, 수정 전 엔진에서도 남은 파일은 `rm -rf`로 정리됩니다.

비차단 의견
- Case 3 준비 순서(인라인 참고)
- 크래시 범위 안의 헤더 없는 파일이 지워지는 쪽은 확인하지 않습니다(인라인 참고)
- PR 본문의 "수정 전 NOK"은 수정 전 엔진 실측이 아니라 소스 추론입니다. 그 점을 적거나 수정 전 엔진 실행 결과를 붙이면 좋겠습니다.

검증
- TC 파일은 작성자 실측 커밋 `c1a2947e8`과 같습니다. 엔진 PR 자체 diff도 실측 head `7f73ec12d3a9`과 현재 head `b0863030f7` 사이에 같습니다(develop merge만 추가).
- `disk_format`이 temp 볼륨 헤더도 flush하므로 kill -9 시점과 무관합니다.

한계
- 빌드·실행은 하지 않았습니다. 수정 전 NOK는 소스 추론이고, 수정 후 OK는 작성자의 OK 15/15에 근거합니다. develop merge 뒤 head의 test_shell 결과는 아직 pending입니다.
```

**Inline comments:**

- `shell/_06_issues/_26_1h/cbrd_26086/cases/cbrd_26086.sh:172`

  ```
  `new_db`가 `rm -rf ${tv_dir}`를 하므로 이 `mkdir`은 효과가 없고, `new_db` 안의 서버 시작은 없는 `temp_volume_path`로 뜹니다(`opendir` 실패 → 32766개 이름 fallback 경로 + 에러 알림). 판정은 175행 덕분에 바뀌지 않지만, 172행을 지우고 `new_db`에서 `rm -rf` 바로 뒤(createdb 전)에 `mkdir -p ${tv_dir}`를 하면 Case 3 준비가 의도한 경로만 탑니다.
  ```

- `shell/_06_issues/_26_1h/cbrd_26086/cases/cbrd_26086.sh:153`

  ```
  범위 밖 헤더 없는 파일이 남는 쪽은 여기서 확인되는데, 범위 안(32766부터 이어진 번호)의 헤더 없는 파일이 지워지는 쪽은 없습니다. 포맷 중 크래시한 temp 볼륨을 치우는 규칙의 나머지 절반이라, 예를 들어 `crash_server` 뒤 0으로 채운 `${db_name}_t32766`을 만들고 `start_server` 뒤 사라졌는지 보는 하위 케이스를 하나 추가하면 회귀 방지가 됩니다(수정 전·후 모두 OK).
  ```
