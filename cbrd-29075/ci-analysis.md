# CBRD-29075 / PR #9314 CI 분석 (head `fdad85247a`, run 50012365955)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge base `a121b471cc` 와 tested base `3d41155f12` 에는 gha-ci 결과가 없다(`baseline=unavailable`). 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽었다. 이 목록은 회귀 판정이 아니고 참고용 관찰이다.

## 요약

- 대상: [CUBRID/cubrid#9314](https://github.com/CUBRID/cubrid/pull/9314) `[CBRD-29075] Raise max_request_* to the core count when it is lower`. head `fdad85247adaadaca0e1935d95ff1b6ab13425d3`, run [50012365955](https://github.com/CUBRID/cubrid/actions/runs/50012365955) attempt 1. cubrid-ci-watch 요청 285.
- 빨간 suite: `test_shell` (실패 1), `test_sql_by_cci` (실패 57). `test_medium` 은 975/975 통과했다. `test_sql` 은 CI에서 SUCCESS이지만 수집 검증에 실패했다.
- 이 PR이 추가한 TC `shell/_06_issues/_26_2h/cbrd_29075/cases/cbrd_29075.sh` 는 shard 14에서 통과했다(JUnit에 failure 요소 없음, 13.053초).
- 관찰: 58건 모두 이 PR과 관계없는 기존 실패의 증상과 맞는다.
  - `cbrd_27923.sh` 판정 2: CDC DDL의 `t17.d2` DOUBLE DEFAULT 값이 `1.0045050792914373e+10` 이고, answer는 `...371e+10` 이다. Chronicle에서 FAIL 185 / PASS 5이다. `cubrid-tcr` 시그니처 `cbrd-27923-2-double-default` 와 CBRD-27923 `suspected` 링크가 이미 있다. answer를 고치는 TC PR [cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)은 아직 OPEN이다.
  - `test_sql_by_cci` 57건: 같은 날 무관한 PR 4개(#9275, #9311, #8848, #9316)와 실패 경로 목록이 같다. PR #9316과는 57건의 `diff.txt` 가 모두 바이트 단위로 같다. `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` (`known_job`)이 적용된다.
- 이 PR은 `src/base/system_parameter.c`, `src/connection/server_support.c`, `src/thread/concurrency_slot.{cpp,hpp}` 과 unit test만 바꾼다(`max_request_*` 하한 보정). CDC DDL 문자열이나 CCI 문자셋 출력과는 관계가 없어 보인다. 이것은 추론이다. 위 비교는 정확한 merge-base 비교가 아니다.
- 다음 조치: private-ex #5871 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 통과 뒤 force-merge 경로를 검토한다. `/run rerun` 으로는 `test_shell` 을 green으로 만들 수 없다(아래 "Rerun 판단").

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3951/3921 | 3920 | 1 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18237/18237 | 18180 | 57 | 0 | 0 |

모든 suite는 run 50012365955 attempt 1이다. PR head에 `gha-ci: test_sql_by_cci` status가 있어서 `test_sql_by_cci` 를 포함했다.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-17T10:17:50Z. exit 4 (`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. `report_mode.py` 결과(기준선 반영 후): `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9314/fdad85247adaadaca0e1935d95ff1b6ab13425d3/observations/20261217T101753.890418785Z-3858904-0`
- 테스트된 엔진: merge `ce7157745a` = head `fdad85247a` + develop `3d41155f12`.
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9314`): merge `80bd300111` = head `2e4e360672` + base `fdb2eccda0`. merge commit은 로컬에 없다.
  - `cubrid-testcases-private-ex` (`tc/pr-9314`): merge `ee41490ac5` = head `b639672c3a` + base `918bf363ba`. merge commit은 로컬에 없다. `cbrd_27923.answer` 는 head와 base에서 내용이 같다(`t17.d2` 값 `1.0045050792914371e+10`). 그래서 이 파일은 정확한 소스로 본다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. 이것은 [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다. 수정 PR [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)은 아직 OPEN이다. PR #9311, #9316에서도 같은 17건으로 같은 오류가 났다.
- `summary_info` 기준으로 `test_sql` 실패는 0건이다. 이 수치는 검증되지 않았다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase | 결과 | 관찰된 증상 | 기준선 분류 | 범주 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 04) | failure | `cbrd_27923-2 : NOK`; `T15 DDL ... CREATE TABLE [dba].[t17] ([d] DOUBLE DEFA` 행 차이. 보존 XML에서 실제값 `1.0045050792914373e+10`, answer `1.0045050792914371e+10` | `uncomparable` | 낡은 answer (CBRD-27923, private-ex #5871) | `unlikely` | 높음 |
| `test_sql_by_cci` | 57건 (shard 03: 2, 06: 54, 08: 1) | failure | CCI 출력의 EUC-KR/BINARY 문자셋, 전각 문자, i18n 문자열 차이 | `uncomparable` | develop 공통 CCI 실패 (`known_job`) | `unlikely` | 높음 |

`test_sql_by_cci` 57건의 경로:

- `sql/_13_issues/_15_2h/cases/bug_bts_17953.sql`, `sql/_13_issues/_16_2h/cases/cbrd_20576.sql`
- `sql/_24_aprium_qa/_01_i18n/issue_9406_somefixes_n_optimizations/cases/_02_string_literal_01.sql`
- `sql/_26_features_920/issue_10161_partition_collate/cases/dev_hash_part_7.sql`, `sql/_26_features_920/issue_10938_zone/cases/002_euckr.sql`
- `sql/_27_banana_qa/issue_12367_comment/cases/comment_on_table_column_01.sql`
- `sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/` 아래 35건 (`case001`, `concat_01`, `concat_02`, `elt_01`, `field_02`, `find_in_set_01`, `hash001`, `hash002`, `insert_01`, `left_01`, `list001`, `lpad_01`, `ltrim_01`, `position_001`, `rang001`, `rang002`, `regexp002`, `replace_001`, `reverse_001`, `right_001`, `rpad_001`, `rtrim_001`, `rtrim_002`, `substr001`, `substr002`, `substring001`, `substring002`, `substring_index001`, `substring_index002`, `to_base64001`, `to_base64002`, `translate001`, `translate002`, `trim001`, `trim002`)
- `sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/` 아래 6건 (`alter_01`, `alter_02`, `alter_03`, `any_some_all`, `is_null_001`, `simple_comparison_expression`)
- `sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/` 아래 9건 (`_01_date_format/cases/_13_ko_KR_euckr_{dt,dt_constant,ts,ts_constant}.sql`, `_04_time_format/cases/_13_ko_KR_euckr_{dt,dt_constant,t,ts,ts_constant}.sql`)
- `sql/_30_banana_pie_qa/issue_20158_string_compression/cases/20158_i18n.sql`

합계: head 실패 58 = `uncomparable` 58. `also_observed_on_base` 0, `additional_on_head` 0, `base_only` 0. 검증된 기준선이 없어서 모두 `uncomparable` 이다.

## 원인 분석

### 1. `cbrd_27923.sh` 판정 2: DOUBLE DEFAULT 값 answer 불일치

- 관찰: 판정 1은 OK이고 판정 2만 NOK이다. diff는 `t17` 의 `DOUBLE DEFAULT` 행에서만 다르다(`diff.txt` 99행 중 55행만 `|` 표시). 보존 XML(shard 04)에 `1.0045050792914373e+10` (실제)과 `1.0045050792914371e+10` (answer)이 있다. 이 증상은 `cubrid-tcr` 시그니처 `cbrd-27923-2-double-default` 의 설명과 같다. Chronicle에서 FAIL 185 / PASS 5이고, 실패한 run에는 다른 PR 100개 이상과 PR 없는 develop dispatch run이 있다. 같은 날 PR #9316 run 50010844967에서도 같은 판정이 실패했다. `cubrid-tcr` note (2026-12-16): "#9056 병합 뒤 develop에서 판정 2가 NOK이다. answer가 CBRD-28060 (#8525) 이전 엔진의 값을 갖고 있다."
- 추론: CBRD-28060 뒤로 바뀐 DOUBLE 기본값 출력에 answer가 맞지 않는다. 이 PR의 `max_request_*` 변경과 무관하다.
- 미확인: 로컬에 merge commit `ee41490ac5` 가 없다. 두 parent의 answer가 같으므로 merge 결과도 같다고 본다.
- 반증 조건: #5871이 병합된 testcase로 실행해도 이 PR head에서만 판정 2가 실패한다.
- 다음 조치: #5871 병합 뒤 새 `/run`.

### 2. `test_sql_by_cci` 57건

- 관찰: 실패 경로 57개가 PR #9275 run 50002566468, #9311 run 50005029645 (base `a121b471cc`), #8848 run 50006937153, #9316 run 50010844967 (base `3d41155f12`)와 같다(차이 0). PR #9316과는 57건의 `diff.txt` 가 모두 바이트 단위로 같다. testcase별 `cubrid-tcr check --case ... --suite sql_by_cci --stack-file` 결과는 57건 모두 `known_job` (규칙 `sql-by-cci-every-branch-20270108`, 2027-01-08 만료, 추적 이슈 없음)이다.
- 추론: develop 공통 CCI 출력 실패이다. 이 PR과 무관하다.
- 미확인: develop에는 `test_sql_by_cci` status가 없다. 그래서 develop 커밋과 직접 비교할 수 없다.
- 반증 조건: 같은 날 다른 develop 기반 run에서 이 57건 중 일부가 통과한다.
- 다음 조치: 없음 (optional suite, 별도 추적).

## 기준선 비교

- `collect-base` (exit 3): target `develop` tip `a121b471cc39812e3fa97768223e949a0306d9d5` = merge base `a121b471cc`. 관측 시각 2026-12-17T10:18:33Z. 4개 suite 모두 `not_observed`. `verify` 결과 `baseline=unavailable`.
- tested base(`tested.engine.merge.base`)는 `3d41155f12ea968a2e2ff547ff21ad1d1be7dd56` 이다. `collect-commit` (exit 3)도 4개 suite 모두 `not_observed` 이다.
- 그래서 정확한 merge-base 비교는 할 수 없다. 위 "무관" 판단은 Chronicle 이력과 다른 PR의 같은 증상에 근거한 추론이다.

## Testcase 이력 (Chronicle)

- `cubrid-tcc 0.3.0`. `sync-data --run 50012365955 --suite test_shell --revisit-limit 0` 성공(observations 3871, partial snapshots 50, unavailable files 63).
- `cbrd_27923.sh` (`history --suite test_shell`): `SEEN_BEFORE`. 현재 실패는 occurrence 424733 (run 50012365955, shard 04, engine `ce7157745a`, testcase_sha 미기록). 전체 occurrence 190 = FAIL 185 / PASS 5. PASS 5건은 PR #9056 (2026-12-09, TC 병합 전) 2건, PR #9244 run 49979219975 2건, PR #9247 run 49979729229 1건이다. `cubrid-tcr` 가 `sync_hint` (`--since 2026-12-11T06:35:27Z --until 2026-12-17T09:52:18Z --suite shell`)를 냈다. 이 구간은 동기화하지 않았다.
- `test_sql_by_cci`: Chronicle이 이 suite를 수집하지 않는다(`UNSUPPORTED_SUITE`). 이력 없음. 대신 `cubrid-ci` 가 보존한 다른 PR bundle과 비교했다(원인 2).
- `cubrid-tc-health pr 9314 --no-fallback` (캐시 스냅샷, 정확한 merge-base 비교가 아님): `all_pr_unrelated=true`, `force_merge_eligible=true`, `flaky=1` (`cbrd_27923`, strict flaky, 14일 실패율 97.7%), 권장 `FORCE_MERGE`. 실패율 97.7%는 무작위 flaky가 아니라 answer 리비전에 따른 상시 실패로 본다.

## 중복 이슈 확인 (`cubrid-jira-dup candidate-find --json`)

- `cbrd_27923` 증상: 직접 맞는 새 후보가 없다. 기존 연결 이슈 CBRD-27923 (Handover)이 추적한다.
- `test_sql_by_cci` 57건: 1순위 [CBRD-28013](https://jira.cubrid.org/browse/CBRD-28013) "[OOS][TODO][CI] 신규 도입 test_sql_by_cci의 feature/oos-merge 실패 57건 트래킹" (Resolved). 같은 57건 규모이다. 그 밖에 CBRD-27314 (sql_by_cci answer 재기준화, Resolved)가 있다. 새 버그 후보로 올리지 않는다. 승인된 `known_job` 규칙이 develop 실패까지 설명한다.

## Rerun 판단

- `split.meta`: 모든 suite `rerun_short=0`. PR 라벨 없음, held 표시 없음.
- `cbrd_27923-2` 는 #5871 병합 전까지 매번 실패한다. `/run rerun` 은 원래 run의 testcase commit을 그대로 쓴다. 그래서 rerun으로 `test_shell` 을 green으로 만들 수 없다.
- `cbrd_27923` 은 `cubrid-tcr` `no_match` 이다(시그니처와 링크는 있지만 승인된 규칙이 없다). `test_sql_by_cci` 는 `known_job` 일 뿐 `known` 이 아니다. 증거도 불완전하다(`test_sql`).
- 결론: 자동 rerun 하지 않는다.

## cubrid-tcr 기록

- 새로 기록한 항목은 없다. `cbrd_27923` 에는 이 run의 증상과 같은 시그니처, CBRD-27923 링크, #5871 note가 이미 있다.
- 제한: `cubrid-tcr 0.2.1` 의 `check --ci-attempt` 는 summary schema v4를 읽지 못해 exit 2로 끝났다. 그래서 testcase별로 `check --case ... --stack-file` 을 실행했다(`cbrd_27923` `no_match`, sql_by_cci 57건 `known_job`). `--record` 로 occurrence에 시그니처를 붙이지 못했다.
- 제안 (승인하지 않음, dry run만 실행): `cbrd_27923` 판정 2용 `known` 규칙.

```text
cubrid-tcr rule add --id cbrd-27923-2-double-default-stale-answer --signature cbrd-27923-2-double-default --issue CBRD-27923 --not-covered "Any cbrd_27923 check other than check 2, or a check-2 diff in a line other than the t17.d2 DOUBLE DEFAULT text. Stops applying once cubrid-testcases-private-ex#5871 merges and a new /run picks it up."
```

  이 규칙은 사용자 승인 뒤 `--yes --approved-by <name>` 으로만 추가한다.

## 우선 조치

1. private-ex #5871 (CBRD-27923 answer 수정) 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 승인 뒤 force-merge 경로를 검토한다.
2. `cbrd_27923` 판정 2용 `known` 규칙(위 제안)을 승인할지 결정한다.
3. CUBRIDQA-1693 수정(cubrid-testtools#793)이 병합되면 `test_sql` 을 다시 검증한다.
4. `cubrid-tcr` 가 summary schema v4를 읽도록 갱신한다.

## 증거 파일

- head 결과/검증: `~/.local/state/cubrid-ci-analyze-pr9314-req285/{status,result,verify,assessment}.json`
- 기준선: `~/.local/state/cubrid-ci-analyze-pr9314-req285/{base-result,base-verify,tb-result,tb-verify}.json`
- 실패 메시지: `test_shell/failures/shell_06_issues_26_2h_cbrd_27923_cases_cbrd_27923_sh-61d9e71c71/message.txt` (sha256 `225770bd1dc4c344…`), `test_sql_by_cci/failures/*/message.txt` 57개
- `cubrid-tcr`/`cubrid-tcc`/`cubrid-jira-dup`/`cubrid-tc-health` 출력: 같은 state 디렉터리의 `tcr-shell-case.json`, `tcr-cci/*.json`, `tcc-*.json`, `dup-*.json`, `tch-pr.json`
