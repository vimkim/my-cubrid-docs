# TC review: CUBRID/cubrid-testcases-private-ex#5216 (CBRD-28140, develop shell TCs)

**Goal:** review the testcase PR for the engine fix [CUBRID/cubrid#8792](https://github.com/CUBRID/cubrid/pull/8792). Check that it covers what #8792 changes, that each check would fail before the fix and pass after it, and that it follows the shell suite's conventions.

**Main result:** this is a real TC, not a placeholder, despite the bot-generated "Draft: TC changes" title and body. It adds three shell TCs (`cbrd_28140`, `cbrd_28140_execv`, `cbrd_28313`) with two C helpers (a fake cub_master and an `execv` LD_PRELOAD shim). It also updates three CBRD-24741 TCs to the new auto-revive rule (give up after 3 quick exits in a row). The checks discriminate before-fix from after-fix behaviour, every wait is bounded, and cleanup is thorough. All seven TCs passed in the engine PR's gha-ci run at the exact engine and TC heads. No defects were found. Two remarks about environment and timing robustness are non-blocking.

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. Proposed GitHub review: `APPROVE` with two non-blocking inline remarks.
- **Follow-up review required:** no. A new review is needed only if the head moves.
- **Correction to the prior engine review.** [code-review-pr8792.md](code-review-pr8792.md) says "No TC change is required" and that `tc/pr-8792` had 0 changed files. Both are out of date. The engine head moved to `fa5c597ba2` (it adds CBRD-28313 and a review follow-up). The CBRD-24741 updates are required: the old `02_logic_01` prv 3 expects `dead` after the first quick exit, and the new engine revives it.

## Snapshot

| Item | Value |
|---|---|
| PR | [CUBRID/cubrid-testcases-private-ex#5216](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5216), author `cubrid-tc-sync-bot` (commits by the engine author), draft, base `develop` ← `tc/pr-8792` |
| Head | `676db2f3fc0c963fc95bd5039f2a20a40d92ec2f` |
| Merge base | `9fc2b3e9e8e87b875a2c719dde7da0df07c03d5d`. `git merge-tree` against develop `d5487422d6` is clean, and develop has not touched these paths since the merge base. |
| Comparison | `diff.patch` in the draft dir, 8 files, +1315/−50, sha256 `87fca5a9…d0d8601` |
| Engine PR | CUBRID/cubrid#8792, base `develop`, head `fa5c597ba2d9e2eff19f57dda9b70801e26f5b23` (open, not draft) |
| Changed paths | `shell/_06_issues/_25_1h/cbrd_24741/{01_basic,02_logic_01,02_logic_02}/cases/*.sh` (modified); `shell/_06_issues/_26_2h/cbrd_28140/cases/{cbrd_28140.sh,cub_fakemaster.c}`, `shell/_06_issues/_26_2h/cbrd_28140_execv/cases/{cbrd_28140_execv.sh,execv_shim.c}`, `shell/_06_issues/_26_2h/cbrd_28313/cases/cbrd_28313.sh` (new) |
| Branch target | develop = engine PR base. OK. |

## Confirmed findings

None.

## Non-blocking remarks

| ID | Kind | File:line (head) | Remark |
|---|---|---|---|
| N-1 | robustness | `cbrd_28140/cases/cbrd_28140.sh:258-264`, `cbrd_28313/cases/cbrd_28313.sh:151-157` | S3 and check 1 build the 84-character `CUBRID_TMP` under `<cases>/t84…`. They write a NOK when the `cases/` path is too long for the master socket path to still fit (above about 91 characters for a 5-digit port). The result then depends on where CTP checks out the suite, not on the engine. CI passed, but a local or differently laid-out runner can fail. A short base such as `mktemp -d /tmp/c28140.XXXXXX` padded to 84 characters removes the dependence. |
| N-2 | timing | `cbrd_28140/cases/cbrd_28140.sh:328-343` | S6-1 counts tries in a loop of 25 × (`sleep 1` + two `grep`s) and expects 4–6 tries at the 5 s `REESTABLISH_INTERVAL`. On a heavily loaded host the loop takes longer than 25 s, and 7 tries become possible. The margin is large (about 5 s across 25 iterations), so the risk is low. Taking the elapsed time from `$SECONDS` and deriving the upper bound from it would make the check exact. |
| N-3 | PR text | PR body | The body is the sync-bot template. The TC headers (`DESCRIPTION` heredocs) describe each scenario and what is not covered, which is enough for review. A one-line summary in the body would help when the PR is found from the engine side. |

## What #8792 changes and what the TC must catch

From the engine PR body and [code-review-pr8792.md](code-review-pr8792.md), checked against `master_connector.cpp` and `master_server_monitor.cpp` at `fa5c597ba2`:

1. A failed first registration ends the server start with exit code 2. Before the fix, it retried without delay, or exited 0 when no master was running.
2. Reconnect after registration uses a 5 s interval and reclaims the socket and the socket file.
3. Bounded waits: 30 s for master to connect to the server's unix socket, and 60 s of master silence during the handshake. Each failure logs -989 with a specific message.
4. A partial answer stays in the current handshake step.
5. Auto-revive gives up after 3 quick exits in a row (within 120 s of the later of fork or registration) and logs one ERROR with "times in a row". A slow exit resets the count. A failed `execv` ends the child with `_exit (127)`.
6. CBRD-28313: -368 and -367 name the server instead of printing garbled text or the literal "server name".

## TC content review

### `cbrd_28140` (new)

| Scenario | Engine path | Check | Pre-fix outcome (by reasoning) |
|---|---|---|---|
| S1 no master | 1 | `rc=2`, new -353, no server left | exit 0 → NOK |
| S3 socket path too long to bind (`CUBRID_TMP` ≥ 84 characters) | 1, 2 | `rc=2`, new -359, no "try to re-establish", no server left | crash (139) or retry loop → NOK |
| S4 duplicate name (second `CUBRID_DATABASES`) | 1 | `rc=2`, new -367, no retry, first server still answers csql | retried as a reconnect → NOK |
| S6 registered server, bind blocked by a directory after master restart | 2 | 4–6 retries and 4–7 -359 in 25 s, sockets +2 at most; re-registers once the directory is removed | no delay: more than 100 retries, killed → NOK |
| S8 master `SIGSTOP` | 3 (60 s) | `rc=2`, -989 "did not answer the registration in time" | waits forever, killed at 150 s → NOK |
| S9 fake master closes after reading the path | 1, 3 | `rc=2`, -989 "closed the connection before…", no socket file | NOK |
| S10 fake master holds the connection | 3 (30 s) | `rc=2`, -989 "did not connect … in time", no socket file | blocks in `accept`, killed → NOK |
| S11 ACCEPTED sent one byte a second | 4 | registers, stays up, exits 0 on fake shutdown | the author says the path was not valid; not verified |

- The engine removes the socket file with `::unlink` (`master_connector.cpp:342`, `:574`). `unlink` cannot remove a directory, so the S6 directory keeps bind failing until the TC removes it. The design holds.
- The error codes match `error_code.h` (-353, -359, -367, -368, -989), and the -989 texts match `master_connector.cpp:399`, `:405`, `:1651`. The "try to re-establish" text goes to stderr (`:1446`), which the TC captures with `2>&1`.
- Bounding: every start goes through `run_bounded` or `wait_until`, with a kill once more than 100 retries are seen. The fake master has `alarm (300)`. A `SIGSTOP`ped master is continued by the `EXIT`/`INT`/`TERM` trap. `cleanup` kills the fake master, servers and masters by pid, filtered by `CUBRID` and `CUBRID_TMP` in `/proc/<pid>/environ`, and deletes both databases and all temporary paths. `finish` restores `cubrid.conf` (`restore_all_conf`) and runs `pkill cub`, which also matches `cub_fakemaster`.
- Counting: the checks compare log counts before and after, so earlier `.err` content does not affect them.

### `cbrd_28140_execv` (new)

- An LD_PRELOAD shim on a fresh `cub_master` only. `SHIM_TARGET` matches `/proc/self/comm`, and `LD_PRELOAD` is removed after load. While a flag file exists, `execv` of `…/cub_server` fails with ENOENT, using only async-signal-safe calls in the forked child.
- Checks: exactly 3 failed `execv` and exactly one new "times in a row" line; one master of this TC with no child process. Before the fix, the child kept running as a second monitor, and master never gave up. The shim `_exit`s from the 5th failure, so the pre-fix case is bounded and gives NOK, not a fork storm.
- Cleanup finds the copies through `SHIM_FLAG` in `/proc/<pid>/environ`. This works because `unsetenv` does not rewrite that region, and forked copies inherit it.

### `cbrd_28313` (new)

- Check 1, bind failure: every new line after `CODE = -368,` reads `Communication error during connect for <db>.`, which matches `cubrid.msg` 368 and `master_connector.cpp:581`. Check 2, duplicate: every new -367 reads `Server <db> already exists.`, and none contains "server name" (`:919`).
- Before the fix, -368 had no argument (garbled text) and -367 printed the literal "server name". Both give NOK.

### CBRD-24741 updates

Read against `revive_server ()` at `fa5c597ba2` (`master_server_monitor.cpp:155-245`). A manually started server is registered with an epoch `last_revived_time`, so its first kill is never counted.

- `01_basic` prv 2: manual start, then kill → R1; kill R1 (count 1) → R2; kill R2 (count 2) → R3; wait 130 s; kill R3 (slow exit, count reset) → R4; kill R4 (count 1) → still revived. If the count were not reset, the R4 kill would be the 3rd and revive would stop. **2-2 discriminates.** prv 16 now restarts master after it sets `auto_restart_server = no`, because master reads the parameter only at start. This fixes a defect in the TC that existed before this PR.
- `02_logic_01` prv 3: R1 is killed about 102 s after it registers, within 120 s. R1 and R2 are revived, and the 3rd quick exit ends in `dead` plus a new "times in a row" line. The old TC expected `dead` after the first quick exit, so the update is needed for the new engine.
- `02_logic_02` prv 9: three revived servers are killed, each found as a new pid in `pgrep` (killed before or after registering, both count). Then `dead` plus the ERROR line. prv 10: R2 is being revived when `cubrid server stop` is issued. A bounded kill loop runs for 15 s, then `dead` with **no** new give-up line, so the stop, not the 3-in-a-row rule, ends the revive. The unbounded background kill loop of the old TC and its `kill -9 $pid1` are gone, which is an improvement.
- Not touched but affected: `04_stress_concurrency_ha` prv 8 (debug builds only) compares `[Server Monitor]` debug lines with `server_monitor.answer`. All 7 expected strings still exist at `fa5c597ba2`. The new "Ignore the stale request" line can appear only when one exit is reported twice, which does not happen on the first kill of a manually started server. The TC passed on the optdebug build in the engine run (below).

### Suite conventions

- Each TC follows the suite pattern: `. $init_path/init.sh`, `init test`, `cubrid_createdb` in its own directory, `change_db_parameter` (backed up by CTP), `write_ok`/`write_nok`, `cleanup` with `cubrid deletedb`, then `finish`. On every abort path, `abort_tc` runs `cleanup` and `finish`.
- Compiled helpers with `xgcc` from `cases/` follow existing TCs in the same folder (`_26_2h/cbrd_27372` with `multiset_bug.c`, `cbrd_27244`, `cbrd_27286`).
- Database names are unique (`cbrd28140`, `cbrd28140x`, `cbrd28313`). The port comes from `get_cubrid_port_id`. S1 checks that no master is running first.
- Folders: new TCs in `_26_2h`, matching their ticket year. The updates stay in `_25_1h/cbrd_24741`.

## CI evidence

Engine PR #8792, gha-ci run [46815622972](https://github.com/CUBRID/cubrid/actions/runs/46815622972), engine `fa5c597ba2d9`, TC `tc/pr-8792@676db2f3fc0c` (the exact head), optdebug shell:

| TC | Result |
|---|---|
| `cbrd_28140` | PASS |
| `cbrd_28140_execv` | PASS |
| `cbrd_28313` | PASS |
| `cbrd_24741/01_basic`, `02_logic_01`, `02_logic_02` | PASS |
| `cbrd_24741/04_stress_concurrency_ha` (not changed) | PASS |

`gha-ci: test_shell` failed overall on `cbrd_28414` and `cbrd_28271` (shard 13) and `cbrd_27139` (shard 43). None of them is in this PR. `cbrd_27139` fails in every indexed run of other PRs on 2026-12-02. `cbrd_28414` fails in three other PRs' runs on the same day. This review did not attribute `cbrd_28271`. "Check TC PRs" fails because the TC is not on TC develop yet, which is expected while this PR is open. The TC PR itself reports no checks. Raw evidence: `ci-evidence.txt` in the draft dir.

## Checks performed

- Read `diff.patch` in full: both C helpers and all six shell files.
- Read the engine PR body and the prior engine review. Checked the error codes, `cubrid.msg` texts, the -989 messages, the stderr text, `unlink` use, `REESTABLISH_INTERVAL`/`UNIXSOCKET_ACCEPT_TIMEOUT`, and the revive and count logic at engine head `fa5c597ba2`.
- CTP helpers in `ctp/develop/CTP/shell/init_path/init.sh`: `wait_until`, `xkill_pid` (SIGKILL), `xgcc`, `change_db_parameter`, `finish`.
- The base versions of the CBRD-24741 TCs, including the `server_revive_status` semantics and the `04_stress` prv 8 answer file.
- Neighbouring `_26_2h` TCs that use `xgcc`. Merge check against develop.
- `cubrid-tcc` history and failures for the engine PR run.

## Limitations

- No TC was run locally (brief: no CUBRID build or run). Pre-fix NOK outcomes come from reasoning over the engine diff and the PR text, not from a pre-fix run. S11's pre-fix failure in particular is the author's claim.
- HA (`ha=yes`) branches of the CBRD-24741 TCs were seen only as part of the CI PASS. Their details were not traced.
- CI evidence is one run per TC. Flakiness across repeated runs is not measured, so the timing windows in N-2, `02_logic_01`'s 100 s sleep against the 120 s threshold, and `01_basic`'s 130 s sleep rest on reasoning.

## Proposed GitHub review (not posted)

**Event:** `APPROVE`

**Body:**

```
판정: 승인 (확인된 결함 없음)

주요 발견
- placeholder가 아닌 실제 TC입니다. cbrd_28140(S1~S11, 가짜 마스터 포함), cbrd_28140_execv(execv shim), cbrd_28313, 그리고 CBRD-24741 TC 3종을 새 자동 재기동 규칙(120초 안의 빠른 종료 연속 3번이면 포기)에 맞춘 수정입니다.
- 각 검사가 수정 전/후를 구분합니다. 종료 코드 2, -353/-359/-367/-368/-989 증가, 재연결 횟수, 소켓 수/소켓 파일, "times in a row" 증가 여부를 봅니다. 오류 코드와 문구는 #8792 head(fa5c597ba2)의 master_connector.cpp, cubrid.msg와 일치합니다.
- 모든 기동과 대기에 상한이 있습니다(run_bounded, wait_until, 재연결 100회 초과 시 kill, 가짜 마스터 alarm). 정리(SIGSTOP 해제 trap, environ으로 거른 pid kill, deletedb, finish의 conf 복원)도 충분합니다.
- 01_basic prv 2-2(느린 종료가 횟수를 초기화)와 02_logic_02 prv 10(정지 요청으로 끝났고 3회 포기로 끝난 것이 아님)이 새 규칙을 잘 구분합니다.

검증
- #8792 gha-ci run 46815622972(engine fa5c597ba2d9, TC tc/pr-8792@676db2f3fc0c, optdebug)에서 이 PR의 7개 TC와 바뀌지 않은 04_stress_concurrency_ha가 모두 PASS입니다. test_shell 실패(cbrd_28414, cbrd_28271, cbrd_27139)는 이 PR의 TC가 아닙니다.
- develop과 merge-tree 충돌 없습니다.

비차단 의견(인라인 2건)
- S3 / cbrd_28313 check 1의 긴 CUBRID_TMP가 cases 경로 길이에 따라 NOK이 될 수 있습니다.
- S6 25초 창은 루프 반복 시간으로 재므로 부하가 크면 길어질 수 있습니다.

한계
- 로컬에서 TC를 돌리지 않았습니다. 수정 전 엔진에서 NOK이 나는지는 코드와 PR 설명으로 판단했습니다(S11은 작성자 설명에 의존).
- CI 결과는 TC당 1회라서 반복 실행 시 flaky 여부는 확인하지 않았습니다.
```

**Inline comments:**

1. `shell/_06_issues/_26_2h/cbrd_28140/cases/cbrd_28140.sh:263`

```
(비차단) cases 경로가 약 91자를 넘으면 엔진과 상관없이 여기서 NOK이 납니다. CTP checkout 위치에 따라 결과가 달라지므로, `mktemp -d /tmp/c28140.XXXXXX` 같은 짧은 경로를 기준으로 84자까지 채우면 경로 길이에 의존하지 않습니다. cbrd_28313.sh:156도 같습니다.
```

2. `shell/_06_issues/_26_2h/cbrd_28140/cases/cbrd_28140.sh:342`

```
(비차단) 창 길이를 `sleep 1` + grep 25회로 재므로, 부하가 큰 호스트에서는 25초보다 길어져 7회가 될 수 있습니다. 여유가 커서 위험은 낮지만, 루프 전후 `$SECONDS` 로 실제 경과 시간을 재고 상한을 그 값에서 계산하면 더 정확합니다.
```
