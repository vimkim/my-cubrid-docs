# CBRD-28849 / PR #9439 CI 분석 (head `2fbab52594`, run 51333278761)

## 요약

- 대상: [CUBRID/cubrid#9439](https://github.com/CUBRID/cubrid/pull/9439) `[CBRD-28849] Make volume writes durable in the order restart needs`. head `2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2`, run [51333278761](https://github.com/CUBRID/cubrid/actions/runs/51333278761) attempt 1, cubrid-ci-watch 요청 366. 분석일 2026-12-23 (Asia/Seoul).
- 빨간 suite는 `test_shell` 하나이고, 실패는 5건이다. 5건 모두 이 PR과의 관계를 `unlikely` 로 본다. 이 PR이 더한 `cbrd_28849.sh` 는 shard 03에서 통과했다.
- 3건은 열린 이슈가 이미 추적한다: `check_option.sh` ([CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871)), `cbrd_25817.sh` ([CBRD-29187](https://jira.cubrid.org/browse/CBRD-29187)), `_06_partition_extend.sh` ([CUBRIDQA-1821](https://jira.cubrid.org/browse/CUBRIDQA-1821)).
- **2건은 열린 이슈가 없는 새 버그 후보이다.**
  - `bug_bts_6809.sh`: [CBRD-29180](https://jira.cubrid.org/browse/CBRD-29180)(Closed, Fixed)의 수정이 들어간 빌드에서 같은 증상이 다시 나왔다. 색인된 실패 중 수정 뒤로는 처음이다.
  - `cbrd_25894.sh`: Ctrl+C 뒤에 보낸 질의가 취소되었다. 색인된 실패는 이번을 포함해 3건이다.
- **자동 rerun은 권하지 않는다.** 새 버그 후보가 있고, `_06_partition_extend.sh` 는 최근 run 17개에서 연속으로 실패해 다시 돌려도 실패할 가능성이 높다.
- 한계: merge base와 tested base에는 수집할 수 있는 CI run이 없다. 같은 커밋의 기준선과 비교하지 못했고, PR 관계 판단은 다른 run의 이력과 코드에 근거한다.

## CI 스냅샷

| Suite | CI 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | validated | 18313/18313 | 18313 | 0 | 0 | 0 |
| `test_shell` | FAILURE | validated | 4028/3998 | 3993 | 5 | 0 | 30 |
| `test_sql_by_cci` | SUCCESS | validated | 18313/18313 | 18313 | 0 | 0 | 0 |

debug와 release 빌드, `Check TC PRs`, `code-style`, `cppcheck`, `license` 는 SUCCESS이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어 이 suite를 포함했다.

## 증거 범위

- 수집기 `cubrid-ci 0.2.0 (86a083ee9cb2, release)`. `collect` exit 0, `verify` exit 0. binary budget 536870912 bytes 중 0 bytes를 썼다.
- `report_mode` 는 `full` 이다. 기준선이 없어 `comparison_scope=none`, `regression_conclusions_allowed=false` 이다.
- 테스트된 엔진: merge `69a7b0cf606bf9c82d2798aecee620a4b9d6bdd4` = head `2fbab52594` + develop `d408232a970be0cf77b1a9b12b31c28ddea210bc`. `test_shell` 은 debug 빌드이다.
- testcase: `cubrid-testcases-private-ex` merge `7f52fa092f` = `634a6f0e71` + `aaf59384fc`, `cubrid-testcases` merge `7a37cb4b83` = `fa89db7a20` + `3381560207`. testtools는 `df75ed59d0` 이다.
- merge 커밋 `7f52fa092f` 는 로컬에 없다. 실패한 TC 5개의 소스는 두 부모에서 blob(또는 디렉터리 tree)이 같으므로 정확한 소스로 본다.

## 실패 목록 (`test_shell`)

| Testcase (shard) | 관찰된 증상 | 기준선 분류 | 추적 이슈 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- |
| `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` (00) | 판정 62만 NOK (63개 중) | `uncomparable` | CBRD-28871 (Confirmed) | `unlikely` | 높음 |
| `shell/_10_plcsql/cbrd_25817/cases/cbrd_25817.sh` (02) | 판정 1 NOK. `cub_pl` 을 끈 뒤 20초 안에 `Result` 가 없음 | `uncomparable` | CBRD-29187 (Confirmed) | `unlikely` | 높음 |
| `shell/_32_features_930/issue_12506_show_heap_header/_06_partition_extend/cases/_06_partition_extend.sh` (37) | `Avg_rec_len` 이 23, 답지는 24 | `uncomparable` | CUBRIDQA-1821 (Open) | `unlikely` | 높음 |
| `shell/_10_plcsql/bug_fix/cbrd_25894/cases/cbrd_25894.sh` (48) | 판정 2 NOK. 오류 2건, PASS 1건 (기대: 1건, 2건) | `uncomparable` | 없음 | `unlikely` | 중간 |
| `shell/_06_issues/_12_2h/bug_bts_6809/cases/bug_bts_6809.sh` (49) | 판정 1, 2 NOK. 재시작이 볼륨 잠금 때문에 실패 | `uncomparable` | 열린 이슈 없음 (CBRD-29180은 Closed) | `unlikely` | 중간 |

head 실패 5건 = 공통 0 + 추가 0 + `uncomparable` 5. 기준선에만 있는 실패는 셀 수 없다. `cubrid-tcr` 판정은 5건 모두 `no_match` 이다. 승인된 `known` 규칙이 없다는 뜻이다.

실패 메시지에서 core나 assertion은 찾지 못했다.

## 원인 분석

### `bug_bts_6809.sh`: 끈 직후의 재시작이 볼륨 잠금에 막힌다 (새 버그 후보)

- 관찰: TC는 `pkill cub*` 로 서버를 끄고 바로 `cubrid server start` 를 부른다. 시작이 다음 오류로 실패했고, 서버가 없으니 판정 1과 2가 NOK가 되었다.

  ```text
  Unable to mount disk volume ".../bug6809/bug6809_lgat". The database ... is in use by user root on process 75590
  ```

- 관찰: 테스트된 엔진에는 CBRD-29180 수정 [`ec98e94c48`](https://github.com/CUBRID/cubrid/commit/ec98e94c48f8d80a9d3f4e190b1bdbaf66adb013)이 들어 있다. 이 수정은 잠금을 쥔 프로세스가 zombie이거나 SIGKILL이 pending일 때만 최대 60초 기다린다. TC 전체가 22초에 끝났으므로 60초를 다 기다리고 실패한 것은 아니다.
- 관찰: 앞선 실패 7건의 오류 문구도 같다. 7건의 빌드는 모두 수정이 merge되기 전에 만들어졌다.
- 추론: 수정이 다루지 않는 종료 경로가 남아 있다. `pkill` 은 SIGKILL이 아니라 SIGTERM을 보낸다. 서버가 아직 zombie가 되기 전이면 `fileio_is_exiting_process ()` 가 거짓을 돌려주어 바로 실패할 수 있다.
- PR 관계: 이 PR은 `file_io.c` 를 고치지만 `fileio_lock ()` 과 그 보조 함수는 바꾸지 않는다. 같은 증상이 이 PR이 없는 빌드 7개에서 나왔다.
- 모르는 것: 실패 순간의 `/proc/<pid>/status` 가 남아 있지 않다. 추론을 재현으로 확인하지 않았다.
- 반증 조건: SIGTERM으로 끈 서버를 바로 재시작할 때 항상 기다리는 것이 확인되거나, 이 PR 엔진에서만 재현되면 틀렸다.
- 다음 행동: CBRD-29180 담당자에게 이 run을 알려, 다시 열지 새 이슈로 다룰지 정한다.

### `cbrd_25894.sh`: Ctrl+C 뒤의 질의가 취소된다 (새 버그 후보)

- 관찰: 첫 질의는 기대대로 취소되었고 두 번째는 `PASS` 이다. TC는 이어서 Ctrl+C를 보내고 곧바로 세 번째 질의를 보낸다. 이 질의가 `ERROR: Has been interrupted.` 로 끝났다.
- 관찰: 앞선 실패 2건도 판정 2이지만 모양이 다르다. run 49576388252는 두 번째 질의가 취소되었다. run 51263911044(PR #9125)는 세 번째 질의가 `Stored procedure execute error: Unexpected internal error` 로 실패했다.
- 추론: 앞서 보낸 인터럽트가 늦게 처리되어 다음 질의에 걸린다. CBRD-25894(Closed)가 고친 증상과 비슷하다.
- PR 관계: 이 PR은 PL, csql, 인터럽트 코드를 바꾸지 않는다. 실패 3건 중 2건은 이 PR이 아닌 run에서 나왔다.
- 모르는 것: 엔진 결함인지, 프롬프트를 기다리지 않는 TC의 시간 문제인지 모른다. 같은 엔진에서 통과와 실패가 함께 나온 기록은 없다.
- 반증 조건: 이 PR 엔진에서만 반복 재현되면 PR 관계 판단이 틀렸다.
- 다음 행동: 새 이슈 등록 여부를 정한다. 세 실패의 모양을 함께 적는다.

### `_06_partition_extend.sh`: `Avg_rec_len` 이 답지와 다르다

- 관찰: diff에서 다른 줄은 `Avg_rec_len` 하나이다.
- 관찰: 2026-12-23T11:39Z 이후 색인된 run 17개(이번 포함)가 모두 실패했다. `cubrid-tcr` note는 이 연속 실패가 develop `d3d26599d0` ([#8688](https://github.com/CUBRID/cubrid/pull/8688)) 이후 시작되었고, 바로 앞 커밋의 run 17개는 모두 통과했다고 기록한다. 이 커밋은 tested base에 들어 있고 merge base에는 없다.
- 추론: 지금은 간헐 실패가 아니라 develop에서 계속 나는 실패이다. CUBRIDQA-1821은 vacuum 진행에 따라 값이 달라진다고 설명하지만, #8688이 값을 바꾸는 경로는 확인되지 않았다.
- 반증 조건: `d3d26599d0` 을 포함한 다른 엔진에서 통과가 반복되면 틀렸다.
- 다음 행동: CUBRIDQA-1821에서 답지나 비교 방식을 고친다.

### `check_option.sh` 판정 62

- 관찰: 두 ALTER와 unload의 종료 코드는 모두 0이고, 두 클래스의 1,000,000행과 fetcher 수 검사도 통과했다. 종료 코드 파일의 시각을 비교하는 마지막 `-nt` 조건에서만 실패했다.
- 추론: CBRD-28871의 증상과 같다. NOK 문구의 hang, 오류, 행 누락은 일어나지 않았다. 이전 head의 [CI 분석](ci-analysis.md)에서도 같은 판정이 실패했다.
- 반증 조건: 이 PR 엔진에서만 재현되면 틀렸다.
- 다음 행동: CBRD-28871의 처리를 따른다.

### `cbrd_25817.sh` 판정 1

- 관찰: `cub_pl` 을 `kill -9` 로 끄고 2초 뒤 보낸 `call session_test_1();` 의 `Result` 가 20초 안에 나오지 않았다. 다른 run 5개의 로그도 같은 문구로 실패했다.
- 추론: CBRD-29187의 증상과 같다.
- 모르는 것: TC가 csql 출력을 지우므로 엔진 문제인지 TC의 시간 문제인지 이 증거로는 가릴 수 없다.
- 반증 조건: 이 PR 엔진에서만 재현되면 틀렸다.
- 다음 행동: CBRD-29187의 처리를 따른다.

## 기준선 비교

- PR head `2fbab52594`, 대상 `develop` 끝 `f197186658fa3183070c1b6a51b5fe70bae74c9a`(관측 2026-12-23T13:55:52Z), merge base도 같은 커밋이다.
- merge base: `collect-base` exit 3, 네 suite 모두 `not_observed`. `baseline` 은 `unavailable` 이다.
- tested base `d408232a97`: `collect-commit` exit 3, 네 suite 모두 `not_observed`.
- 두 커밋에 연결된 run이 없다는 뜻이며, 통과했다는 뜻은 아니다.

## Testcase 이력

`cubrid-tcc 0.3.0`. 이 run의 `test_shell` 을 `sync-data --run` 으로 색인한 뒤 `history` 를 조회했다. 건수는 스냅샷 기준이라 같은 run이 두 번 세어질 수 있다.

| TC | 이번 실행 ID | FAIL / PASS (전체 색인) | 2026-12-22T13:04Z 이후 | 통과와 실패가 함께 나온 엔진 |
| --- | --- | --- | --- | --- |
| `check_option.sh` | 486151 | 194 / 3540 | 71 / 89 | 19개 |
| `cbrd_25817.sh` | 486153 | 29 / 3795 | 20 / 135 | 4개 |
| `_06_partition_extend.sh` | 486188 | 80 / 3785 | 19 / 140 | 6개 (모두 연속 실패 전) |
| `cbrd_25894.sh` | 486199 | 3 / 3824 | 2 / 153 | 없음 |
| `bug_bts_6809.sh` | 486200 | 8 / 3821 | 5 / 145 | 1개 (`cd5b6c86fc`, 수정 전) |

- 증상은 보존된 JUnit XML로 비교했다: `bug_bts_6809.sh` 는 앞선 7건 전부(469411, 469471, 469274, 466330, 464174, 453924, 436070), `cbrd_25894.sh` 는 2건 전부(402862, 477488), `cbrd_25817.sh` 5건, `_06_partition_extend.sh` 4건, `check_option.sh` 3건.
- 한계: 최근 실행에는 testcase SHA가 비어 있다. 2026-12-11 ~ 2026-12-23 구간의 색인 공백은 기록만 하고 채우지 않았다.
- 참고(캐시된 스냅샷): `cubrid-tc-health` 는 `cbrd_25894.sh` 를 `lax_flaky` 로 분류한다. 같은 커밋의 재실행 통과가 없다는 뜻이다.
- 반복 이력은 같은 원인을 증명하지 않으며 CI 요구 사항을 면제하지 않는다.

## 중복 이슈 확인

`cubrid-jira-dup candidate-find --json` 을 실패 5건에 돌렸다(색인 동기화 2026-12-23T13:59:27Z).

- `check_option.sh` 와 `cbrd_25817.sh` 의 1순위는 각각 CBRD-28871과 CBRD-29187이다.
- `cbrd_25894.sh`: 직접 관련된 후보는 Closed인 CBRD-25894뿐이다.
- `bug_bts_6809.sh`: 같은 증상의 후보가 없다. CBRD-29180은 `cubrid-tcr` 의 `fixed_by` 링크로 찾았다.
- 이 도구는 CBRD만 색인한다. JIRA 전체를 TC 이름으로 찾은 JQL에서도 두 TC의 열린 이슈는 월간 EPIC CBRD-28582뿐이다.

## Rerun 판단

- `/run rerun` 을 막는 조건은 찾지 못했다: 같은 head, `rerun_short=0`, `rerun_gone=0`, 죽은 shard 없음. `held` 값은 직접 읽지 못했다.
- `auto_rerun` 은 `false` 이다. 새 버그 후보가 2건 있고, 승인된 `known` 규칙이 없으며, `_06_partition_extend.sh` 는 계속 실패하고 있다. 개인 CI 정책도 flaky 실패의 같은 head 자동 rerun을 0회로 둔다.

## `cubrid-tcr` 기록과 규칙 제안

- signature 3건: `bug-bts-6809-restart-lgat-locked`, `cbrd-25894-check2-interrupt`, `cbrd-25817-result-timeout`. 다시 돌린 `check --record` 가 실패 5건을 모두 signature에 연결했다.
- link 1건: `cbrd_25894.sh` 에 CBRD-25894를 `suspected` 로 연결했다.
- note 2건: `bug_bts_6809.sh`(수정 뒤 첫 실패), `cbrd_25894.sh`(실패 3건의 모양).
- 규칙 제안 1건(dry run만, 승인 전): `cbrd-25817-cbrd-29187`, signature `cbrd-25817-result-timeout`, 이슈 CBRD-29187.
- 검토 필요: `bug_bts_6809.sh` 의 `fixed_by` CBRD-29180 링크는 그대로 두었다. 이번 실패와 맞지 않을 수 있다.

## 할 일

1. `bug_bts_6809.sh` 재발을 CBRD-29180 담당자에게 알리고, 다시 열지 새 이슈로 다룰지 정한다.
2. `cbrd_25894.sh` 의 새 이슈를 등록할지 정한다.
3. CUBRIDQA-1821을 먼저 처리한다. 고쳐지기 전에는 `d3d26599d0` 이후 develop을 합친 PR의 `test_shell` 이 계속 실패할 수 있다.
4. 규칙 제안의 승인 여부를 정한다.

## 증거 파일

기준 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9439/2fbab52594f40a3964529bfd47cbbd7b7b8c9ca2/`

- `observations/20261223T135532.984955116Z-176049-0/result.json`: 수집 기록
- `providers/github-actions/runs/51333278761/attempts/1/test_shell/summary.json`: 검증된 shell summary
- `providers/github-actions/runs/51333278761/attempts/1/test_shell/failures/*/message.txt`, `diff.txt`: 실패 5건의 원문
- `providers/github-actions/runs/51333278761/attempts/1/test_shell/raw/shards/03/linux_shell_64bit_optdebug.xml`: `cbrd_28849.sh` 통과 기록
