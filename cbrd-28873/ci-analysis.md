# CBRD-28873 CI 분석: PR #9287 gha-ci run 49782146853 (경고 보고서)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** 수집기 `cubrid-ci` 가 네 suite를 모두 검증하지 못했고(`report_mode` = `warning`), merge-base의 CI 결과도 없다. 아래 "보조 증거"는 수집기 밖에서 읽은 자료이며 검증된 증거를 대신하지 않는다.

## Summary

- 결과: run 49782146853 (attempt 1)은 `failure` 다. GitHub 상태는 `test_shell` 과 `test_sql_by_cci`(선택 suite)가 FAILURE, `test_medium`, `test_sql`, 두 빌드가 SUCCESS다.
- 수집이 실패한 이유: CUBRID/cubrid#9144(`b018845236`, 2026-12-15)가 `split.meta` 의 `tc_sha`/`tc_branch` 와 shard의 `tc.read` 를 없앴다. `cubrid-ci 0.2.0` 은 아직 이 값을 요구한다. 이 PR의 문제가 아니며 같은 날 #9222, #9275 수집도 같은 오류로 실패했다.
- 보조 증거가 가리키는 것: 실패 58건(shell 1, sql_by_cci 57)은 모두 같은 날 다른 PR에서도 같은 모양으로 나왔다. 이 PR과의 관계는 `unlikely` 로 본다.
- 이 PR이 더한 shell TC `cbrd_28873` 은 shard 30에서 실패 기록 없이 끝났다(10.1초).
- 다음 행동: testcase PR [private-ex #5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)이 병합된 뒤 새 `/run shell` 을 돌린다. `/run rerun 49782146853` 은 원래 run의 TC 커밋을 그대로 쓰므로 고쳐진 정답을 가져오지 못한다.

## Identity

| 항목 | 값 |
| --- | --- |
| PR head | `548d0700b71838d5c6a39462f701c6040b9581c5` |
| 대상 브랜치 / merge base | `develop`, 둘 다 `5ec2446b1cd5f042a22b5f7e7607c6dfed1d9d5c` |
| 실제로 시험한 엔진 | `5e64f26e4897bb93e1670807c7a6cc41fbd2a371` (PR head와 merge base의 임시 병합, push되지 않음) |
| 공개 testcase | `3d7c479f7805b1f063fc83b0468b9d5c1e8ecc0e` (`tc/pr-9287` `c735b0c550` + develop `02e50a8d66`) |
| private-ex testcase | `79ff32057d0ea49ad3547b3e389cb7d14f05028f` (`tc/pr-9287` `7aef8ce988` + develop `8750d230df`) |
| PR의 엔진 변경 | `src/storage/double_write_buffer.cpp` 한 파일 (+2/-1) |

## Suite states

| Suite | GitHub 상태 | 수집 상태 | 검증된 summary |
| --- | --- | --- | --- |
| `test_medium` | SUCCESS | `collection_failed` | 없음 |
| `test_sql` | SUCCESS | `collection_failed` | 없음 |
| `test_shell` | FAILURE | `collection_failed` | 없음 |
| `test_sql_by_cci` | FAILURE | `collection_failed` | 없음 |

- `cubrid-ci collect` exit 4, `verify` exit 3. 네 suite의 진단은 모두 `malformed evidence: split.meta is missing tc_sha` 다.
- acquisition ledger는 비어 있다. 보존된 shard도, 실패한 shard도 기록되지 않았으므로 shard 단위 상태는 모두 unknown이다. binary 예산은 536870912바이트 중 0바이트를 썼다.
- 관측: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9287/548d0700b71838d5c6a39462f701c6040b9581c5/observations/20261216T121157.737119448Z-2138782-0`
- `github-actions: Check TC PRs` FAILURE는 TC PR(private-ex #5897, 공개 #5149)이 열려 있을 때 걸리는 게이트로 보고 회귀 실패와 따로 센다. 최종 병합 handoff에서 처리한다.

## Baseline

`cubrid-ci collect-base` 는 exit 3, baseline은 `unavailable` 이다. merge base `5ec2446b1c` 에 연결된 CI 결과가 네 suite 모두 없다(`not_observed`). 따라서 실패 58건은 모두 `uncomparable` 이다. 다른 PR에서 같은 실패가 났다는 사실은 이 비교를 대신하지 않는다.

## 보조 증거 (수집기 밖, 미검증)

수집기가 새 형식을 지원하지 않아 CI 증거 서버의 같은 run 파일과 `cubrid-tcc 0.3.0` 보관본을 읽기 전용으로 확인했다. 두 실패 suite의 `collect/held` 는 비어 있고 `rerun_short` 는 0이다.

| Suite | 계획한 케이스 | `failed.list` | 실패 shard |
| --- | --- | --- | --- |
| `test_medium` | 975 | 0 | - |
| `test_sql` | 18224 | 0 | - |
| `test_shell` | 3932 | 1 | 42 |
| `test_sql_by_cci` | 18224 | 57 | 03 (2), 06 (54), 08 (1) |

### 1. `cbrd_27923.sh` 판정 2 NOK

- 케이스: `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh`. 판정 1, 3, 4, 5는 OK다.
- 관찰: `t17.d2` 의 DOUBLE 기본값이 정답은 `1.0045050792914371e+10`, CDC 출력은 `1.0045050792914373e+10` 이다.
- 관찰: 이 케이스는 #9056과 함께 2026-12-16 11:30 KST에 develop에 들어왔다. Chronicle에는 이후 52개 PR의 실패가 있고, 통과 2건은 모두 병합 전 #9056 브랜치의 것이다. #9184와 #9077의 실패 로그에서도 같은 T15 줄이 다르다.
- 관찰: private-ex #5871(draft, 열림)이 정답의 이 값 하나를 고친다. 작성자는 #8525(CBRD-28060, `b4f3293605`)가 NUMERIC 리터럴을 DOUBLE로 정확히 읽게 된 뒤 정답이 낡았다고 설명한다. `b4f3293605` 는 시험한 merge base에 들어 있다.
- 추론: 엔진 결함이 아니라 낡은 정답이다. PR 관계 `unlikely`, 신뢰도 높음.
- 반증 조건: #5871이 들어간 TC로 돌린 run에서도 판정 2가 NOK이면 이 설명은 틀렸다.
- `cubrid-tcr check`: `no_match`(승인된 규칙 없음). `cubrid-jira-dup` 1순위는 CBRD-27923이고 #5871도 이 이슈에 걸려 있어 새 버그 후보로 올리지 않는다.

### 2. `test_sql_by_cci` 57건

- 관찰: 57건 모두 실제 출력에 깨진 문자(U+FFFD)가 있다. 내용을 확인한 케이스에서는 EUC-KR 등 멀티바이트 문자열 자리가 깨졌다.
- 관찰: 같은 날 실패한 다른 `sql_by_cci` run 58개가 이 57건을 모두 포함하고, 그중 50개는 목록이 완전히 같다. #9286의 run 49781342509와는 커밋 SHA를 뺀 실패 본문 57건이 모두 같다.
- `cubrid-tcr check`: shard 03, 06, 08 모두 `known_job`(규칙 `sql-by-cci-every-branch-20270108`, 연결된 이슈 없음).
- 추론: CCI 출력 경로의 문자셋 처리 문제이며 PR 관계는 `unlikely`, 신뢰도 높음. 정확한 원인은 unknown이다.
- 반증 조건: 이 PR이 없는 같은 develop 커밋의 `sql_by_cci` run에서 이 57건이 통과하면 이 설명은 틀렸다.
- 한계: `cubrid-tcc` 는 이 suite를 지원하지 않아 이력은 unavailable이다. `cubrid-jira-dup` 에서 같은 증상의 이슈를 찾지 못했다.

<details>
<summary>실패한 57개 케이스</summary>

```text
03  sql/_13_issues/_15_2h/cases/bug_bts_17953.sql
03  sql/_13_issues/_16_2h/cases/cbrd_20576.sql
06  sql/_24_aprium_qa/_01_i18n/issue_9406_somefixes_n_optimizations/cases/_02_string_literal_01.sql
06  sql/_26_features_920/issue_10161_partition_collate/cases/dev_hash_part_7.sql
06  sql/_26_features_920/issue_10938_zone/cases/002_euckr.sql
06  sql/_27_banana_qa/issue_12367_comment/cases/comment_on_table_column_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/case001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/concat_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/concat_02.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/elt_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/field_02.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/find_in_set_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/hash001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/hash002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/insert_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/left_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/list001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/lpad_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/ltrim_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/position_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/rang001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/rang002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/regexp002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/replace_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/reverse_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/right_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/rpad_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/rtrim_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/rtrim_002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substr001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substr002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substring001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substring002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substring_index001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/substring_index002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/to_base64001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/to_base64002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/translate001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/translate002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/trim001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/trim002.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/alter_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/alter_02.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/alter_03.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/any_some_all.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/is_null_001.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/simple_comparison_expression.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/_13_ko_KR_euckr_dt.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/_13_ko_KR_euckr_dt_constant.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/_13_ko_KR_euckr_ts.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/_13_ko_KR_euckr_ts_constant.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/_13_ko_KR_euckr_dt.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/_13_ko_KR_euckr_dt_constant.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/_13_ko_KR_euckr_t.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/_13_ko_KR_euckr_ts.sql
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/_13_ko_KR_euckr_ts_constant.sql
08  sql/_30_banana_pie_qa/issue_20158_string_compression/cases/20158_i18n.sql
```

</details>

## Unknowns

- 검증된 suite summary와 testcase 판정 수. 새 형식을 읽는 수집기가 있어야 한다.
- merge base `5ec2446b1c` 에서 같은 케이스의 결과.
- Chronicle은 새 형식 run의 `testcase_sha` 를 비워 두며, 전체 범위에 색인되지 않은 run이 3452개 있다.

## Actions

1. private-ex #5871의 검토와 병합을 기다린다. 병합되면 새 `/run shell` 을 돌린다. 지금 재실행해도 같은 케이스가 다시 실패한다.
2. `cubrid-ci` 가 `plan/checkout` 의 `[checkout]` 줄과 임시 병합 엔진 SHA를 읽도록 고친다(failure-tracker #101). 고친 뒤 이 run을 다시 수집하면 검증된 보고서를 쓸 수 있다.
3. 아래 known-issue 규칙 제안을 승인할지 정한다.

## `cubrid-tcr` 기록

- 추가: signature `cbrd-27923-2-double-default`, link CBRD-27923(`suspected`), note(#5871과 재실행 주의점).
- 제안(미승인, 기록되지 않음): 규칙 `cbrd-27923-2-double-default-stale-answer`, signature `cbrd-27923-2-double-default`, issue CBRD-27923. 이 signature는 판정 2의 NOK 줄만 보므로, `t17.d2` 줄이 아닌 다른 차이는 규칙이 다루지 않는다고 적었다.
- 수집 파일이 없어 `check --ci-attempt --record` 는 실행하지 못했다. `cubrid-tc-health refresh --wait` 는 120초 안에 끝나지 않았다.

## Evidence files

- 수집기: `cubrid-ci 0.2.0 (2e30adb921cc, release)`, 수집 시각 2026-12-16 12:12 UTC.
- shell 실패 본문: Chronicle execution 411363, `test-results/linux_shell_64bit_optdebug.xml`, sha256 `51e932883d88b7f55ddf98f99f3b5c1bcfdc61a674f49747cf7720479dd7f92e`
- `shell/collect/failed.list` sha256 `532442ab3c4481cd7a24a3952724ff675a7d46eaaff510f7639fc4e65e68cde0`
- `sql_by_cci/collect/failed.list` sha256 `9fc0ccab47b9fe8507b0f4680eed81f95d75e14cddd911bed2314cc7d568f4ff`
