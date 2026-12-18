# CBRD-29065 / PR #9315 CI 분석 (head `28e0ce64f9`, run 50302292872)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge-base이자 tested base인 `a26e778570` (develop tip)에는 gha-ci 결과가 없다(`baseline=unavailable`). 아래 실패 목록은 검증된 `test_shell` summary에서 읽었다. 이 목록은 회귀 판정이 아니고 참고용 관찰이다.

## 요약

- 대상: [CUBRID/cubrid#9315](https://github.com/CUBRID/cubrid/pull/9315) `[CBRD-29065] Leave and report an OOS chain on a read error at reclaim`. head `28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76`, run [50302292872](https://github.com/CUBRID/cubrid/actions/runs/50302292872) attempt 1. cubrid-ci-watch 요청 296.
- 빨간 suite: `test_shell` (실패 2). `test_medium` 975/975, `test_sql_by_cci` 18261/18261 통과. `test_sql` 은 CI에서 SUCCESS이지만 수집 검증에 실패했다.
- 관찰: 2건 모두 이 PR과 관계없는, 여러 PR에서 간헐적으로 나는 실패의 증상과 맞는다.
  - `bug_bts_5342.sh` 하위 판정 7, 8: CASE 1 (`remove_log_archive_interval_in_secs=0`)에서 마지막으로 한도를 넘은 보관 로그(`5342_lgar006`)가 지워지지 않아 보관 로그 4개가 남았다. 2026-12-17~18에 무관한 PR 8개(#8973, #9115, #9307, #9317, #9322, #9333, #9255, #9327)에서 같은 7/8-of-16 모양이 났다. 엔진 이슈 [CBRD-29158](https://jira.cubrid.org/browse/CBRD-29158) (Open)이 이 증상을 설명한다. 자정 판정 TC 수정 [CBRD-29014](https://jira.cubrid.org/browse/CBRD-29014) (Resolved)는 이 run에 이미 들어 있지만 이 증상을 다루지 않는다.
  - `apis_1125.sh` 케이스 19 (`_19_trailing_dot_host_name`): `localhost.` 로 접속할 때 `ERROR -21013`. [CBRD-28420](https://jira.cubrid.org/browse/CBRD-28420) (Open)이 추적한다. `cubrid-tcr` 시그니처 `apis-1125-19-trailing-dot-host` 와 같다.
- 이 PR은 OOS 회수 경로(`oos_file.cpp`)와 `page_buffer.c` 의 페이지 읽기 실패 처리(단위 테스트용 읽기 실패 주입 포함)를 바꾼다. 보관 로그 삭제 데몬, checkpoint, JDBC 호스트 이름 해석과는 관계가 없어 보인다. 이것은 추론이다. 위 비교는 정확한 merge-base 비교가 아니다.
- 다음 조치: `/run rerun 50302292872` (shell만, light shard 1개). 두 실패 모두 같은 설정에서 PASS와 FAIL이 함께 관측된 간헐 실패이고, rerun 결격 조건이 없다(아래 "Rerun 판단").

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3969/3939 | 3937 | 2 | 0 | 30 |
| `test_sql_by_cci` | SUCCESS | completed | validated | 18261/18261 | 18261 | 0 | 0 | 0 |

모든 suite는 run 50302292872 attempt 1이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 `test_sql_by_cci` 를 포함했다. `build (debug)`, `build (release)` 는 SUCCESS이다.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-18T13:59:54Z. exit 4 (`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. `report_mode.py`: `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9315/28e0ce64f9f69fab95c4585c51dbdcec2d1d6f76/observations/20261218T135956.178447199Z-1050595-0`
- 테스트된 엔진: merge `bbc530dd53` = head `28e0ce64f9` + develop `a26e778570`.
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9315`): merge `c61dbe593e` = head `89e6a3dcc4` + base `bb4257a6bf`.
  - `cubrid-testcases-private-ex` (`tc/pr-9315`): merge `58efb1c407` = head `31d22ac59c` + base `7f746e1d6d`. merge commit은 로컬에 없다. `bug_bts_5342.sh` blob(`dcc6298a1e`)과 `apis_1125` 케이스 19 answer blob(`9d5321a5b8`)이 head와 base에서 같다. 그래서 두 파일은 정확한 소스로 본다. base `7f746e1d6d` 는 CBRD-29014 TC 수정 `7540fe3647` (private-ex #5960, 2026-12-18 07:48Z 병합)을 포함한다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다(수정 [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)). PR #9311, #9314, #9316에서도 같은 17건으로 같은 오류가 났다. `summary_info` 기준 `test_sql` 실패는 0건이지만 검증되지 않은 수치이다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase | 결과 | 관찰된 증상 | 기준선 분류 | 범주 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_11_1h/bug_bts_5342/cases/bug_bts_5342.sh` (shard 15) | failure | `bug_bts_5342-7 : NOK`, `bug_bts_5342-8 : NOK` (16개 중). 판정 7 직전 `ls` 에 `5342_lgar006`~`lgar009` 4개 | `uncomparable` | develop 엔진 동작에 따른 간헐 실패 (CBRD-29158) | `unlikely` | 높음 |
| `test_shell` | `shell/_06_issues/_26_2h/apis_1125/cases/apis_1125.sh` (shard 38) | failure | `_19_trailing_dot_host_name-19 : NOK`; `jdbc:cubrid:localhost.:<port>` 접속 2건이 `ERROR -21013 Cannot connect to a broker[CAS INFO-localhost.:<port>...`, answer는 `OK` | `uncomparable` | 간헐 환경/TC 실패 (CBRD-28420) | `unlikely` | 높음 |

합계: head 실패 2 = `uncomparable` 2. `also_observed_on_base` 0, `additional_on_head` 0, `base_only` 0. 검증된 기준선이 없어서 모두 `uncomparable` 이다.

## 원인 분석

### 1. `bug_bts_5342.sh` 판정 7, 8: CASE 1의 마지막 보관 로그가 지워지지 않음 (CBRD-29158)

- 관찰:
  - TC 구조(정확한 소스 `dcc6298a1e`): CASE 1은 새 보관 로그가 생길 때마다 3개 앞 보관 로그가 30초 안에 지워졌는지 판정하고(이 run에서 판정 1~7), 부하가 끝난 뒤 60초 안에 보관 로그가 3개가 되는지 판정한다(판정 8). CASE 2(판정 9~16)는 모두 OK이다.
  - `message.txt`: 판정 7 직전의 `ls -lh 5342` 에 `5342_lgar006`, `lgar007`, `lgar008`, `lgar009` 4개가 있다. 판정 7 차례에 지워졌어야 할 `lgar006` 이 30초 뒤에도 남아 있었고, 60초 뒤에도 4개가 남아 판정 8도 NOK이다.
  - 실행 시각: 22:21:45~22:29:47 KST. 자정을 넘기지 않았다.
  - Chronicle 보존 XML 15건을 읽었다(execution 438303, 438421, 434423, 433614, 433845, 432356, 431338, 431058, 430542, 430226, 426717, 426478, 416567, 416052, 413856). 2026-12-17~18의 PR #8973, #9115, #9307, #9317, #9322, #9333, #9255, #9327 run이 모두 같은 `7, 8 NOK / 16` 모양이다. 그보다 앞선 2026-12-16~17 실패는 `6, 7 NOK / 14~15` 모양으로, 보관 로그 수가 다를 뿐 같은 CASE 1 마지막 판정 두 개이다.
  - 일별 Chronicle 결과: 12-15 FAIL 2 / PASS 123, 12-16 FAIL 1 / PASS 111, 12-17 FAIL 6 / PASS 121, 12-18 FAIL 9 / PASS 73. 같은 설정에서 PASS가 대부분이다. `cubrid-tc-health` 캐시 스냅샷도 strict flaky로 분류한다(14일 FAIL 19 / PASS 1323, 17개 PR).
  - `cubrid-jira-dup candidate-find` 가 [CBRD-29158](https://jira.cubrid.org/browse/CBRD-29158) "[Log] 쓰기가 멈추면 보호가 풀린 보관 로그가 다음 보관 로그가 생길 때까지 지워지지 않음" (Open, 2026-12-18 생성)을 찾았다. 이 이슈는 `bug_bts_5342` CASE 1에서 "마지막 보관 로그가 생길 때 checkpoint가 3개 앞 보관 로그를 아직 붙잡고 있어, 데몬이 그 앞까지만 지우고, checkpoint가 보호를 푼 뒤에는 데몬을 깨우는 곳이 없어 4개가 남는다"고 설명한다. 이 run의 모양과 같다.
- 추론: develop 엔진의 보관 로그 삭제 데몬이 checkpoint의 보호 해제 때 깨어나지 않는 동작 때문에, checkpoint 타이밍에 따라 CASE 1이 간헐적으로 실패한다. 이 PR은 `log_page_buffer.c` 나 checkpoint, 보관 로그 삭제를 바꾸지 않는다.
- 미확인: 이 run의 `5342_lginf` 내용(보존되지 않음). 그래서 checkpoint가 `lgar006` 을 붙잡았는지는 직접 확인하지 못했다.
- 반증 조건: 같은 engine/TC 리비전으로 다시 실행해도 판정 7, 8이 계속 실패하고, 같은 시기 다른 PR run은 통과한다. 또는 `5342_lginf` 에 checkpoint의 "not needed any longer" 줄이 없는데도 보관 로그가 남는다.
- 다음 조치: `/run rerun` 으로 재확인한다. 근본 수정은 CBRD-29158(엔진)과 그에 맞춘 TC 대기 시간 조정이다. `cubrid-tcr` 에 시그니처, `suspected` 링크, 노트를 추가했다(아래).

### 2. `apis_1125.sh` 케이스 19: `localhost.` 접속 실패 (CBRD-28420)

- 관찰: 케이스 1~18, 20~45는 OK이다. 케이스 19만 `localhost.` (끝에 점이 있는 호스트 이름)로 broker에 접속하지 못한다. 일별 Chronicle 결과는 2026-12-12~18에 매일 FAIL 2~8 / PASS 45~123이다. `cubrid-tcr` 에는 이미 시그니처 `apis-1125-19-trailing-dot-host`, `tracks` 링크 CBRD-28420, 노트(PR #9316 분석)가 있다. 최근 실패 run은 PR #9349, #9115, #9306, #9281, #9327, #9316과 PR 없는 develop dispatch run이다.
- 추론: runner의 이름 해석이 `localhost.` 를 처리하지 못하는 환경 의존 실패이다. 이 PR과 관계가 없다.
- 미확인: runner `cubrid-arc-586zc-runner-kb8rd` 의 resolver 설정.
- 반증 조건: 같은 engine과 testcase 리비전으로 다시 실행했을 때 케이스 19가 계속 실패하고, develop의 다른 run은 계속 통과한다.
- 다음 조치: CBRD-28420 담당자의 수정을 기다린다. `known` 규칙 추가를 제안한다(아래).

## 기준선 비교

- pin: head `28e0ce64f9`, target `develop` = `a26e778570`, merge base `a26e778570` (2026-12-18T14:00:34Z 관측).
- `cubrid-ci collect-base` exit 3. 발견 방식 `exact_commit_links` (커밋의 status와 check run 전체, 저장소 전체 workflow 검색 없음). 후보 run 0개, 네 suite 모두 `not_observed`. `verify` 결과 `baseline=unavailable`.
- 따라서 head 실패는 모두 `uncomparable` 이다. 위의 다른 PR 비교는 Chronicle 이력 문맥이고, 정확한 merge-base 분류가 아니다.

## 테스트케이스 이력

- 도구: `cubrid-tcc 0.3.0`. `cubrid-tcc sync-data --run 50302292872 --suite test_shell --revisit-limit 0` 첫 시도는 "another Chronicle writer is active" 로 exit 2, 재시도는 성공했다(inserted 0, partial 50, unavailable_files 61, missing_remaining 3452).
- 조회: `cubrid-tcc history <case> --suite test_shell --json`.
  - `bug_bts_5342`: `SEEN_BEFORE`. 대상 occurrence id 438303 (run 50302292872, shard 15, FAIL, engine `bbc530dd53`). 첫 실패 2026-11-27(PR #8796).
  - `apis_1125`: `SEEN_BEFORE`. 대상 occurrence id 438326 (run 50302292872, shard 38, FAIL, engine `bbc530dd53`). 시각이 기록된 가장 이른 실패는 2026-11-13(PR #8526)이다. 시각이 없는 occurrence도 있다.
- 공백: `cubrid-tcr` 가 `cubrid-tcc sync-data --since 2026-12-11T06:35:27Z --until 2026-12-18T13:34:23Z --suite shell --revisit-limit 0` 을 권한다. 분석 중에는 실행하지 않았다. history status는 `UNKNOWN` (freshness `FRESH`).
- 이력은 증상이 같다는 것만 보여 준다. 원인이 같다는 것이나 PR 무관함을 증명하지는 않는다.

## Rerun 판단

- `test_shell` `split.meta`: `rerun_short=0`, `rerun_gone=0`, `rerun_unrun=0`, build recipe `cubridci/cubridci:develop|-m optdebug`. PR head는 `28e0ce64f9` 그대로이다. run은 완료되었고 하루가 안 되었다. 결격 조건이 없다.
- 두 실패 모두 같은 엔진·TC 설정에서 PASS와 FAIL이 함께 관측된 간헐 실패이다(위 Chronicle 이력). `cubrid-tcr` `known` 규칙은 없다(둘 다 `no_match`). PR 결함이나 새 버그 후보는 없다.
- 권장: PR에 `/run rerun 50302292872` 를 남긴다. shell만 light shard 1개로 실패 2건을 다시 실행한다.
- `test_sql` 의 수집 실패는 CI 결과가 아니라 수집기 쪽 문제이다(CUBRIDQA-1693). rerun으로 바뀌지 않는다.

## `cubrid-tcr` 기록

- 제약: `cubrid-tcr check --ci-attempt <test_shell>` 이 `summary.json has schema_version 4; this cubrid-tcr reads 2, 3` 로 exit 2. 그래서 testcase마다 `check --case ... --stack-file message.txt` 로 확인했다(둘 다 `no_match`). `--record` 일괄 기록은 하지 못했다.
- 쓰기:
  - `signature add shell/_06_issues/_11_1h/bug_bts_5342/cases/bug_bts_5342.sh --suite shell --id bug-bts-5342-case1-archive-not-removed --text "bug_bts_5342-7 : NOK"`
  - `link ... bug_bts_5342.sh --suite shell --issue CBRD-29158 --relation suspected --signature bug-bts-5342-case1-archive-not-removed`
  - `note ... bug_bts_5342.sh --suite shell` (이 run의 판정 7/8 의미, 실행 시각, 같은 모양의 PR 목록, CBRD-29014 수정이 이 증상을 다루지 않음)
- `cubrid-tc-health refresh --wait`: 300초 timeout으로 끝났다(필수 아님).
- 제안(승인하지 않음):
  - `cubrid-tcr rule add` — `bug_bts_5342` 시그니처 `bug-bts-5342-case1-archive-not-removed` 를 CBRD-29158에 묶는 `known` 규칙.
  - `cubrid-tcr rule add` — `apis_1125` 시그니처 `apis-1125-19-trailing-dot-host` 를 CBRD-28420에 묶는 `known` 규칙.

## 우선 조치

1. `/run rerun 50302292872` 로 shell 실패 2건을 재확인한다.
2. 위 두 `known` 규칙 제안을 검토한다(사용자 승인 필요).
3. CBRD-29158(엔진)과 CBRD-28420(환경/TC)의 진행을 지켜본다. 이 PR의 작업은 아니다.
4. testtools #793 반영 뒤 `test_sql` 을 검증된 증거로 다시 수집한다.

## 증거 파일

- head 결과/검증: `~/.local/state/cubrid-ci-analyze-pr9315-req296/{status,result,verify,assessment}.json`
- 기준선: `~/.local/state/cubrid-ci-analyze-pr9315-req296/{base-result,base-verify}.json`
- 실패 증거: `.../pr-9315/28e0ce64f9.../providers/github-actions/runs/50302292872/attempts/1/test_shell/failures/{shell_06_issues_11_1h_bug_bts_5342_cases_bug_bts_5342_sh-5a91a88989,shell_06_issues_26_2h_apis_1125_cases_apis_1125_sh-6770e4b84e}/`
- 이력/중복: `~/.local/state/cubrid-ci-analyze-pr9315-req296/{tcc-hist-bug_bts_5342,tcc-hist-apis_1125,tcr-bug_bts_5342,tcr-apis_1125,tch-pr,dup-5342}.json`, `sym-5342.txt`
