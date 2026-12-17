# CBRD-28820 CI 분석: PR #9275 gha-ci run 50002566468 (경고 보고서)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge-base와 tested base의 CI 결과도 없다. 아래 실패 분석은 검증된 `test_shell`, `test_sql_by_cci` summary를 읽은 것이지만, 회귀 판정이 아니라 참고용 관찰이다.

## Summary

- 결과: run [50002566468](https://github.com/CUBRID/cubrid/actions/runs/50002566468) (attempt 1)에서 `test_shell` 과 `test_sql_by_cci`(선택 suite)가 FAILURE이다. `test_medium`, `test_sql`, 두 빌드, lint 계열 검사, `Check TC PRs` 는 SUCCESS이다.
- 실패 59건: `test_shell` 2건, `test_sql_by_cci` 57건. 세 묶음 모두 같은 날 이 PR과 관계없는 다른 PR에서도 같은 증상으로 나왔다. 이 PR과의 관계는 `unlikely` 로 본다. 새 버그 후보는 없다.
- 이 PR이 더한 shell TC `shell/_40_guava/cbrd_28820/cases/cbrd_28820.sh` 는 shard 36에서 통과했다(59.0초).
- `report_mode` 가 `warning` 인 이유: `test_sql` 은 GitHub 상태가 SUCCESS인데도 shard 01 JUnit이 PL/CSQL 하위 범주 17개 케이스를 빠뜨렸다(summary_info 3560 통과, JUnit 3543 통과). 수집기가 이 불일치를 무결성 오류로 거부했다. 이것은 CTP의 알려진 결함이며 PR과 관계가 없다.
- 다음 행동: private-ex [#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)(draft)이 병합된 뒤 새 `/run shell` 을 실행한다. `/run rerun 50002566468` 은 원래 run의 TC 커밋을 그대로 쓰므로 `cbrd_27923` 판정 2를 고치지 못한다. 그 전에 병합하려면 리뷰 통과 뒤 `/cubrid-pr-merge 9275` 의 force-merge 경로를 쓴다.

## Identity

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#9275](https://github.com/CUBRID/cubrid/pull/9275) (draft), `[CBRD-28820] Test vacuum abort on failed OOS reclaim intent` |
| PR head | `bbc320accdddf805af7932fe3006f99b17ef228f` |
| 대상 브랜치 tip / merge base | `develop` `a121b471cc39812e3fa97768223e949a0306d9d5` / `5c72a93aeeed1fe71a15cfe12c815349552c0ae7` |
| 실제로 시험한 엔진 | `6afada952b9d9110b5f8a21e1eb9adf09904a634` (head `bbc320accd` + base `a121b471cc` 임시 병합, push되지 않음) |
| 공개 testcase | `dc99c85f174c5ce5f3b5ca524fc5cdd4354c3c3e` (`tc/pr-9275` `8fbbc4bd63` + develop `a4ca714aa3`) |
| private-ex testcase | `403645bfe993cb3348bc0c2ffc336ffa16fc2cfe` (`tc/pr-9275` `c62093b34b` + develop `918bf363ba`) |
| testtools | `develop` `01c8d8f6136f69d01e26aaec0e69962235f02efc` |
| PR의 엔진 변경 | `fault_injection.c/.h`(FI `800002` 와 OOM handler 추가), `vacuum_oos.cpp/.hpp`(FI 검사와 unit-test 전용 hook), `unit_tests/oos/` |
| 수집 | `cubrid-ci 0.2.0 (0ccbb00bee57, release)`, 관측 시각 2026-12-17T09:00:48Z |
| 관측 디렉터리 | `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9275/bbc320accdddf805af7932fe3006f99b17ef228f/observations/20261217T090039.348399571Z-86562-0` |

PR의 엔진 변경은 FI `800002` 가 켜졌을 때만 동작한다. unit-test hook은 `CUBRID_UNIT_TEST_ENABLED` 빌드에만 들어간다. 시험한 base `a121b471cc` 의 `fault_injection.h` 는 `800000`, `800001` 만 쓰므로 번호는 겹치지 않는다.

## Suite states

| Suite | GitHub 상태 | 수집 상태 | 검증된 summary | 계획 / 실행 / 통과 / 실패 / 건너뜀 |
| --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | `completed` | `validated` | 975 / 975 / 975 / 0 / 0 |
| `test_sql` | SUCCESS | `collection_failed` | 없음 | 알 수 없음 (수집 거부) |
| `test_shell` | FAILURE | `completed` | `validated` | 3951 / 3921 / 3919 / 2 / 30 |
| `test_sql_by_cci` | FAILURE | `completed` | `validated` | 18236 / 18236 / 18179 / 57 / 0 |

- `cubrid-ci collect` exit 4(`identity_or_integrity`), `cubrid-ci verify` exit 3. assessment는 `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial` 이다. `report_mode.py` 결과는 `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}` 이다.
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. 이것은 [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이며, 수정은 [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)에 있다. 이 run은 testtools `01c8d8f613` 을 썼다.
- acquisition ledger: 모든 suite의 모든 shard가 `retained` 이다(`test_medium` 1, `test_shell` 50, `test_sql` 10, `test_sql_by_cci` 10). binary 예산은 536870912바이트 중 0바이트를 썼다.
- `test_sql` 의 GitHub 상태는 SUCCESS지만, 이 보고서는 그 suite의 testcase 판정을 검증하지 못했다.

## Baseline

- merge base: `cubrid-ci collect-base` exit 3, `verify` 결과 baseline `unavailable` 이다. merge base `5c72a93aee` 에 연결된 gha-ci 결과가 네 suite 모두 없다(`not_observed`, 후보 run 0개).
- tested base: `cubrid-ci collect-commit a121b471cc --suite test_shell --suite test_sql_by_cci` exit 3이다. 두 suite 모두 `not_observed` 이다.
- 따라서 실패 59건은 모두 `uncomparable` 이다. `also_observed_on_base` 0, `additional_on_head` 0, `base_only` 0. 아래에서 다른 PR의 같은 실패를 인용하지만, 이 정보로 merge-base 비교를 대신하지 않는다.

## Failure inventory

| # | Suite | Testcase | 증상 | 기준선 분류 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | `test_shell` (shard 36) | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` | 판정 2 NOK: `t17.d2` DOUBLE 기본값 출력 `...373e+10`, 정답 `...371e+10` | `uncomparable` | `no_match` (signature `cbrd-27923-2-double-default` 있음, 규칙 없음) | `unlikely` | 높음 |
| 2 | `test_shell` (shard 01) | `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | case 62 NOK: `fetchers and DDL (alter) on a class not unloaded yet` (870.8초) | `uncomparable` | `no_match` (signature `check-option-62-fetchers-ddl` 있음, 규칙 없음) | `unlikely` | 높음 |
| 3 | `test_sql_by_cci` (shard 03 2건, 06 54건, 08 1건) | 57건, 아래 목록 | EUC-KR, BINARY charset 문자열이 CCI 출력에서 깨진다(U+FFFD) | `uncomparable` | `known_job` (규칙 `sql-by-cci-every-branch-20270108`, 이슈 없음, 2027-01-08 만료) | `unlikely` | 높음 |

## 실패 묶음별 분석

### 1. `cbrd_27923.sh` 판정 2 NOK

- 관찰: 판정 1은 OK, 판정 2는 NOK이다. `diff cbrd_27923.answer cdc.log` 의 T15 줄에서 `[d2] DOUBLE DEFAULT` 값만 다르다. 정답은 `1.0045050792914371e+10`, 출력은 `1.0045050792914373e+10` 이다.
- 관찰: testcase 파일(`cbrd_27923.sh` blob `b95e1c93a5`, `cbrd_27923.answer` blob `d485577aa6`)은 private-ex 병합의 head와 base에서 같다. 그래서 읽은 소스가 시험한 소스와 정확히 같다. 이 PR의 TC branch는 이 파일들을 바꾸지 않는다.
- 관찰: Chronicle에는 178건이 있다(FAIL 173, PASS 5). PASS는 #9056 병합 전 브랜치 run 2건과 오늘 #9244, #9247 run에서 나왔다. PASS가 나온 이유는 확인하지 않았다(unknown). 오늘 #9259(run 50003537619, 실행 423298)의 보관 결과에도 같은 `1.0045050792914373e+10` 이 있다.
- 관찰: `cubrid-tcr` 노트에 따르면, 이 실패는 #9056이 병합된 뒤 develop에서 판정 2가 계속 NOK이다. 정답은 CBRD-28060(#8525) 이전 엔진의 값을 담고 있다. draft TC PR private-ex #5871이 이 값 하나를 고친다. #5871은 2026-12-17 현재 열린 draft이다.
- 추론: 엔진 결함이 아니라 정답이 낡은 것이다. 이 PR의 변경(vacuum OOS FI)은 CDC DDL 텍스트를 만드는 경로와 관계가 없다.
- 반증 조건: #5871을 포함한 TC로 이 PR을 다시 돌려도 판정 2가 NOK이면 이 설명은 틀렸다.
- 다음 행동: #5871 병합 뒤 새 `/run shell` 을 실행한다.

### 2. `check_option.sh` case 62 NOK

- 관찰: case 1~61과 63은 OK이고, case 62만 `NOK fetchers and DDL (alter) on a class not unloaded yet: a hang, an error, or rows missing` 이다. 실행 시간은 870.8초였고, runner는 10분 초과를 표시했다.
- 관찰: `check_option.sh`(blob `ef1bb9d74c`)는 private-ex 병합의 두 부모에서 같다.
- 관찰: Chronicle에는 3124건이 있다(FAIL 70, PASS 3054). 오늘 #9283, #9304, #9307, #9303, #9298, #9246에서도 실패했다. #9283(run 49997930692, 실행 423593)의 보관 결과에 같은 `check_option-62 : NOK fetchers and DDL (alter)` 문구가 있다.
- 관찰: `cubrid-tcr` 에서 이 testcase는 [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871)(Confirmed, `[TC][flaky]`)과 `tracks` 관계로 연결되어 있다.
- 추론: unloaddb fetcher와 ALTER가 같이 도는 케이스의 간헐 실패이다. 이 PR은 unloaddb나 DDL 경로를 바꾸지 않는다.
- 반증 조건: 이 PR의 엔진에서 case 62가 계속 재현되고 develop 엔진에서는 재현되지 않으면 이 설명은 틀렸다.
- 다음 행동: 없음. CBRD-28871의 처리를 따른다.

### 3. `test_sql_by_cci` 57건

- 관찰: 내용을 확인한 두 케이스(`concat_01.sql`, `bug_bts_17953.sql`)는 `euckr_bin` 문자열 자리 또는 전각 문자 자리가 깨진 바이트로 출력되었다. 57건의 경로는 BINARY charset, `ko_KR_euckr` date/time format, `002_euckr.sql` 같은 i18n 케이스에 몰려 있다.
- 관찰: CI 증거 서버의 `failed.list` 를 읽기 전용으로 비교했다. 같은 날 관계없는 PR #9259(run 50003537619), #9279(run 50011678063), #9043(run 50002268219)의 실패 57건과 경로가 정확히 같다. [cbrd-28873 CI 분석](../cbrd-28873/ci-analysis.md)(PR #9287)도 같은 57건을 기록했다. 이 피어 목록은 `cubrid-ci` 가 검증한 증거가 아니다.
- 관찰: `cubrid-tcr check` 결과는 57건 모두 `known_job` 이다. 규칙의 `not_covered` 는 "test_sql and other suites" 이므로 이 suite의 실패는 규칙 범위 안이다. `cubrid-tcc` 는 이 suite를 지원하지 않는다(`suite_not_collected`). 그래서 이력은 unavailable이다.
- 추론: CCI 출력 경로의 문자셋 처리 문제이고 develop 공통 실패이다. 정확한 원인은 unknown이다.
- 반증 조건: 같은 develop tip에서 이 PR이 없는 `sql_by_cci` run이 이 57건을 통과하면 이 설명은 틀렸다.
- 다음 행동: 없음. 선택 suite이며 규칙 `sql-by-cci-every-branch-20270108` 은 2027-01-08에 만료된다.

<details>
<summary>실패한 57개 케이스</summary>

```text
03  sql/_13_issues/_15_2h/cases/bug_bts_17953.sql
03  sql/_13_issues/_16_2h/cases/cbrd_20576.sql
06  sql/_24_aprium_qa/_01_i18n/issue_9406_somefixes_n_optimizations/cases/_02_string_literal_01.sql
06  sql/_26_features_920/issue_10161_partition_collate/cases/dev_hash_part_7.sql
06  sql/_26_features_920/issue_10938_zone/cases/002_euckr.sql
06  sql/_27_banana_qa/issue_12367_comment/cases/comment_on_table_column_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/ (35건)
      case001 concat_01 concat_02 elt_01 field_02 find_in_set_01 hash001 hash002 insert_01 left_01 list001
      lpad_01 ltrim_01 position_001 rang001 rang002 regexp002 replace_001 reverse_001 right_001 rpad_001
      rtrim_001 rtrim_002 substr001 substr002 substring001 substring002 substring_index001 substring_index002
      to_base64001 to_base64002 translate001 translate002 trim001 trim002
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/ (6건)
      alter_01 alter_02 alter_03 any_some_all is_null_001 simple_comparison_expression
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/ (4건)
      _13_ko_KR_euckr_dt _13_ko_KR_euckr_dt_constant _13_ko_KR_euckr_ts _13_ko_KR_euckr_ts_constant
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/ (5건)
      _13_ko_KR_euckr_dt _13_ko_KR_euckr_dt_constant _13_ko_KR_euckr_t _13_ko_KR_euckr_ts _13_ko_KR_euckr_ts_constant
08  sql/_30_banana_pie_qa/issue_20158_string_compression/cases/20158_i18n.sql
```

</details>

## Testcase history

- 도구: `cubrid-tcc 0.3.0`. 이 run의 `test_shell` 결과는 다른 Chronicle writer가 이미 색인했다. 그래서 이 분석의 `sync-data --run 50002566468` 은 "another Chronicle writer is active" 로 6회 거절되었지만, 현재 실패는 occurrence 423357(`cbrd_27923`, shard 36)과 423322(`check_option`, shard 01)로 색인되어 있다. 두 occurrence 모두 엔진 `6afada952b` 와 맞는다. `testcase_sha` 는 Chronicle에서 `provenance_unresolved` 로 비어 있다.
- 질의: `cubrid-tcc history <case> --suite test_shell --json`. `cubrid-tcr show` 의 history 상태는 두 케이스 모두 `UNKNOWN` (freshness `FRESH`)이다.
- 증상 확인에 쓴 보관 증거: 실행 423298(#9259, `test-results/linux_shell_64bit_optdebug.xml`)과 423593(#9283, 같은 파일). 두 파일 모두 해시 검증 뒤 같은 문구를 담고 있었다.
- 보조 증거 `cubrid-tc-health pr 9275 --no-fallback` (캐시된 스냅샷, 2026-12-17T09:02:59Z): 두 shell 실패를 모두 strict flaky, `pr_unrelated` 로 분류하고 `FORCE_MERGE` 를 권한다. 이 결과는 merge-base 비교가 아니며 `report_mode` 를 바꾸지 않는다.
- 이력이 있다고 해서 원인이 같다는 것은 증명되지 않는다. CI 요구 사항도 면제되지 않는다.

## JIRA 중복 확인

`cubrid-jira-dup candidate-find --json` 을 세 묶음 모두에 실행했다.

| 묶음 | 1순위 후보 | 판단 |
| --- | --- | --- |
| `cbrd_27923` 판정 2 | CBRD-28871(다른 TC), CBRD-28755 등 | 이미 `cubrid-tcr` 에서 CBRD-27923(Handover)과 `suspected` 로 연결되어 있다. 새 이슈는 필요하지 않다. |
| `check_option` case 62 | CBRD-28871 | 같은 증상이다. 이미 `tracks` 로 연결되어 있다. |
| `sql_by_cci` 57건 | CBRD-20140(Closed), CBRD-20086(Confirmed, ko_KR.euckr), CBRD-27314(Resolved, sql_by_cci answer) | 같은 증상의 열린 이슈는 찾지 못했다. 승인된 `known_job` 규칙이 이미 develop 공통 실패로 다루므로 새 버그 후보로 올리지 않는다. 규칙에 추적 이슈가 없는 것은 별도 정리 과제이다. |

## Rerun 판단

- `split.meta`: `test_shell`, `test_sql_by_cci` 모두 `rerun_short=0`, `rerun_unrun=0` 이다. 두 suite 모두 `held` marker가 없다(HTTP 404).
- `/run rerun 50002566468` 은 원래 run의 testcase 커밋을 쓴다. 그래서 `cbrd_27923` 판정 2는 다시 실패하고, `test_shell` 은 green이 될 수 없다. `test_sql_by_cci` 57건도 develop 공통 실패라서 다시 실패한다.
- 자동 rerun 조건(모든 실패가 `known` 규칙, 검증된 flaky 이력, 또는 죽은 shard로 설명됨)을 만족하지 않는다. 두 shell 실패는 `no_match`, sql_by_cci는 `known_job` 이다. standing 자동 rerun 한도도 0이다.

## `cubrid-tcr` 기록과 제안

- 기록하지 못함: `cubrid-tcr 0.2.1` 의 `check --ci-attempt` 는 `cubrid-ci 0.2.0` 의 summary schema 4를 읽지 못하고 exit 2로 끝났다(`this cubrid-tcr reads 2, 3`). 그래서 `--record` 로 occurrence에 signature를 붙이지 못했다. 대신 `check --case ... --stack-file message.txt` 로 59건을 하나씩 확인했다. failure-tracker #109에 기록했다.
- 새 signature, link, note: 없음. 두 shell 증상에 맞는 signature와 이슈 연결이 이미 있다.
- 사용자 승인이 필요한 규칙 제안(dry run 출력, 아무것도 쓰지 않음):
  - `cbrd-27923-2-double-default-known`: signature `cbrd-27923-2-double-default`, issue CBRD-27923. `not_covered`: "Any cbrd_27923 check other than 2, and any check-2 diff other than the t17.d2 DOUBLE default (answer ...371e+10, output ...373e+10). Retire when cubrid-testcases-private-ex#5871 merges."
  - `cbrd-28871-check-option-62-known`: signature `check-option-62-fetchers-ddl`, issue CBRD-28871. `not_covered`: "Any check_option case other than 62, a core or server crash, or a test that stops with a timeout before case 62."

## Actions

1. private-ex #5871 병합 뒤 새 `/run shell` 을 `cubrid-ci-trigger` 로 실행한다. 그러면 `cbrd_27923` 판정 2가 사라질 것으로 예상한다.
2. 그 전에 병합하려면 리뷰 통과 뒤 `/cubrid-pr-merge 9275` 로 force-merge 경로를 쓴다(`cubrid-tc-health` 캐시: `all_pr_unrelated`, `FORCE_MERGE`).
3. 위 두 `cubrid-tcr rule add` 제안을 승인할지 결정한다.
4. 도구 정비(별도 작업): `cubrid-tcr` 의 summary v4 지원(failure-tracker #109), `~/.cargo/bin` 이 agent PATH에 없는 문제(failure-tracker #110), `test_sql` 수집을 막는 testtools의 CUBRIDQA-1693 수정 반영.

## Evidence files

- head 관측: `.../pr-9275/bbc320accdddf805af7932fe3006f99b17ef228f/observations/20261217T090039.348399571Z-86562-0/result.json`
- 검증된 summary: `.../pr-9275/bbc320accdddf805af7932fe3006f99b17ef228f/providers/github-actions/runs/50002566468/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- 실패 메시지와 diff: 같은 경로의 `test_shell/failures/*/message.txt`, `diff.txt`, `test_sql_by_cci/failures/*/`
- 분석 작업 파일(보존하지 않는 임시 파일): `/tmp/cubrid-ci-analysis-pr9275-req279/` (`status.json`, `result.json`, `verify.json`, `assessment.json`, `base-result.json`, `base-verify.json`, `tb-result.json`, `tcr-cases.jsonl`, `tch-pr.json`, `jd-*.json`, `peer/*.list`)
