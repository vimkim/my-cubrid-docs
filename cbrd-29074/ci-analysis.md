# CBRD-29074 / PR #9311 CI 분석 (head `1107f595d3`, run 50005029645)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge-base(`a121b471cc`)의 gha-ci 결과도 없다. 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽은 것이지만, 회귀 판정이 아니라 참고용 관찰이다.

## 요약

- 대상: [CUBRID/cubrid#9311](https://github.com/CUBRID/cubrid/pull/9311) `[CBRD-29074] Fix integer overflow in OOS stub offset bounds checks`, head `1107f595d3def3dcfe6e9194fab514ef2747458d`, run [50005029645](https://github.com/CUBRID/cubrid/actions/runs/50005029645) attempt 1. cubrid-ci-watch 요청 280.
- 빨간 suite: `test_shell` (실패 2), `test_sql_by_cci` (실패 57). `test_medium` 은 975/975 통과했다. `test_sql` 은 CI에서 SUCCESS이지만 수집 검증에 실패했다.
- 관찰: 59건 모두 이 PR과 관계없는 기존 실패의 증상과 맞는다.
  - `cbrd_27923.sh` 판정 2: 2026-12-16 TC 추가 뒤 107개 PR에서 실패한다. CBRD-27923과 `suspected` 로 연결되어 있다. TC 수정 PR private-ex #5871은 아직 OPEN이다.
  - `cbrd_23990_qcache_overflow.sh`: 간헐 실패이다(CBRD-28883, `tracks`).
  - `test_sql_by_cci` 57건: 같은 develop base(`a121b471cc`)를 쓴 PR #9275 run 50002566468과 실패 목록이 같다. 57건 모두 diff가 바이트 단위로 같다. `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` (`known_job`)이 적용된다.
- 이 PR의 변경(OOS stub offset 경계 검사)은 CDC DDL 문자열, query cache 목록, CCI 문자셋 변환과 관계가 없어 보인다. 이것은 추론이다. 위 비교 근거는 정확한 merge-base 비교가 아니다.
- 다음 조치: private-ex #5871 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 통과 뒤 force-merge 경로를 검토한다. `/run rerun` 은 `test_shell` 을 green으로 만들 수 없다(아래 "Rerun 판단").

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3950/3920 | 3918 | 2 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18236/18236 | 18179 | 57 | 0 | 0 |

모든 suite는 run 50005029645 attempt 1이다. `test_sql_by_cci` 는 PR head에 `gha-ci: test_sql_by_cci` status가 있어 포함했다.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-17T09:33Z, exit 4(`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`. `report_mode.py` 결과: `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9311/1107f595d3def3dcfe6e9194fab514ef2747458d/observations/20261217T093301.868802531Z-1485565-0`
- 테스트된 엔진: merge `9f76ba4c27` = head `1107f595d3` + develop `a121b471cc`.
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9311`): merge `dc91381b7a` = head `beb52348d4` + base `a4ca714aa3`.
  - `cubrid-testcases-private-ex` (`tc/pr-9311`): merge `c70976a533` = head `88d190a3cd` + base `918bf363ba`. merge commit은 로컬에 없다. `88d190a3cd` 는 base 위에 초기화 commit 1개뿐이라서, 관련 파일은 `918bf363ba` 에서 읽었다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다. 수정 [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)은 아직 OPEN이다. PR #9275 (2026-12-17T09:00Z)에서도 같은 17건으로 같은 오류가 났다. 다시 수집해도 결과는 같을 것으로 예상한다.
- `summary_info` 기준으로 `test_sql` 실패는 0건이지만, 이 수치는 검증되지 않았다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase | 관찰된 증상 | baseline | tcr verdict | 연결 이슈 | PR 관련성 | 확신도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 44) | `cbrd_27923-2 : NOK`, `diff cbrd_27923.answer cdc.log failed`, T15 `CREATE TABLE [dba].[t17] ([d] DOUBLE DEFA…` 줄 차이 | uncomparable | `no_match` (signature `cbrd-27923-2-double-default` 있음, 규칙 없음) | CBRD-27923 (Handover, suspected) | unlikely | 높음 |
| `test_shell` | `shell/_37_elderberry/cbrd_23990_qcache_overflow/cases/cbrd_23990_qcache_overflow.sh` (shard 26) | `cbrd_23990_qcache_overflow-1 : NOK`, `diff qcache_result.log plandump_result.log failed` | uncomparable | `no_match` | CBRD-28883 (Confirmed, tracks) | unlikely | 중간 |
| `test_sql_by_cci` | 57건 (아래 목록) | euckr 문자열이 CCI 출력에서 깨진다. 예: `cast('문자열 2' as varchar collate euckr_bin)` → `������ 2`, `date_format(..., _euckr'%d.%M.%Y')` → `31.7��.2012`, `time_format` 의 `[오후]` → `[����]` | uncomparable (PR #9275와 동일) | `known_job` (`sql-by-cci-every-branch-20270108`) | 없음 (규칙에 추적 이슈 없음) | unlikely | 높음 |

집계: head 실패 59 = shell 2 + sql_by_cci 57. `also_observed_on_base` 0, `additional_on_head` 0, `uncomparable` 59, `base_only` 0 (merge-base 증거 없음).

<details>
<summary>test_sql_by_cci 실패 57건 (shard / 디렉터리 / 건수)</summary>

```text
03  sql/_13_issues/_15_2h/cases/bug_bts_17953.sql
03  sql/_13_issues/_16_2h/cases/cbrd_20576.sql
06  sql/_24_aprium_qa/_01_i18n/issue_9406_somefixes_n_optimizations/cases/_02_string_literal_01.sql
06  sql/_26_features_920/issue_10161_partition_collate/cases/dev_hash_part_7.sql
06  sql/_26_features_920/issue_10938_zone/cases/002_euckr.sql
06  sql/_27_banana_qa/issue_12367_comment/cases/comment_on_table_column_01.sql
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_00_String_Functions_and_Operators/cases/ (35건)
06  sql/_27_banana_qa/issue_16066_BINARY_charset/_01_Comparison_Expression/cases/ (6건)
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_01_date_format/cases/ (4건)
06  sql/_27_banana_qa/issue_5765_timezone_support/_04_existing_functions/_02_type_casting_functions/_04_time_format/cases/ (5건)
08  sql/_30_banana_pie_qa/issue_20158_string_compression/cases/20158_i18n.sql
```

</details>

## 실패 묶음별 관찰

이 절은 관찰과 추론을 나눈다. warning 모드이므로 근본 원인 결론이 아니다.

### `cbrd_27923.sh` 판정 2

- 관찰: diff는 T15 줄(`t17` 의 DOUBLE DEFAULT)에서만 다르다. 보관된 diff는 줄을 60자에서 자르므로 값 자체는 보이지 않는다. answer(`918bf363ba`)는 `[d2] DOUBLE DEFAULT 1.0045050792914371e+10` 이다. 등록된 signature `cbrd-27923-2-double-default` 는 출력이 `...373e+10` 이라고 기록한다.
- 관찰: TC는 2026-12-16 02:30Z private-ex #5590(`aa126d169`, 엔진 PR #9056)으로 추가되었다. Chronicle에는 FAIL 175건, PASS 5건이 있다. 실패는 2026-12-16 04:41Z부터 여러 PR에서 계속된다. `cubrid-tc-health` 캐시는 실패 160 / 통과 4, 107개 PR로 집계한다.
- 관찰: `cubrid-tcr` note는 answer가 CBRD-28060(#8525) 이전 엔진의 DOUBLE 기본값을 담고 있다고 기록한다. 수정 TC PR [cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)은 OPEN이다.
- 추론: 이 PR과 관계없는 TC answer 문제이다.
- 미확인: 이 run의 정확한 출력 값. 보관된 diff가 잘려 있다.
- 반증: #5871 병합 뒤 새 `/run` 에서도 이 PR에서만 판정 2가 실패하면 추론이 틀린 것이다.

### `cbrd_23990_qcache_overflow.sh`

- 관찰: 증상은 `;info qcache` 결과와 `cubrid plandump` 결과의 캐시 목록 차이이다. 이것은 CBRD-28883 제목의 증상과 같다. Chronicle에는 FAIL 20건, PASS 3222건이 있다. 실패는 2026-10-28부터 PR #8212, #8309, #7819, #8142, #8858, #9100, #9159, #9292, develop push run(PR 없음) 등 서로 다른 엔진에서 나왔다. `cubrid-tc-health` 캐시는 strict flaky(14일 동안 실패 9 / 통과 1332)로 분류한다.
- 추론: 동시 질의 타이밍에 따른 간헐 실패이며 이 PR과 관계없다.
- 반증: 같은 head에서 재실행할 때마다 실패하면 추론이 틀린 것이다.

### `test_sql_by_cci` 57건

- 관찰: PR #9275 run 50002566468(엔진 merge base `a121b471cc`, testcase base `a4ca714aa3`)의 실패 목록이 57건 모두 같다. `diff.txt` 도 57건 모두 바이트 단위로 같다. 증상은 euckr 문자셋 문자열이 CCI 결과에서 깨지는 것이다. 같은 run의 CSQL `test_sql` 은 CI에서 SUCCESS이다(검증되지 않음).
- 관찰: `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` 은 `known_job` 이다. `not_covered` 는 "test_sql and other suites"이며, sql_by_cci의 이 증상을 제외하지 않는다.
- 추론: develop 공통 실패이며 이 PR과 관계없다.
- 반증: 같은 develop base의 다른 PR에서 이 57건이 통과하면 추론이 틀린 것이다.

## Baseline 비교

- `cubrid-ci collect-base` exit 3, `verify` exit 3, `baseline=unavailable`. pin: head `1107f595d3`, target `develop` tip `a121b471cc`, merge base `a121b471cc` (관측 2026-12-17T09:34:10Z). 네 suite 모두 `not_observed` 이다. develop push run은 test shard를 실행하지 않는다.
- 정확한 merge-base 비교는 할 수 없다. 대신 같은 엔진 base와 testcase base를 쓴 PR #9275의 검증된 bundle과 비교했다. 이 비교는 참고용이며, 회귀 판정을 대신하지 않는다.

## Testcase history

- 도구: `cubrid-tcc 0.3.0`. `sync-data --run 50005029645 --suite test_shell --revisit-limit 0` 이 성공했다(observations 3950, `unavailable_files` 61).
- 질의: `cubrid-tcc history <case> --suite test_shell --json`. 현재 occurrence는 `cbrd_27923` 423737(shard 44), `cbrd_23990_qcache_overflow` 423719(shard 26)이다. 두 occurrence 모두 엔진 `9f76ba4c27` 과 맞는다. `testcase_sha` 는 Chronicle에서 비어 있다.
- `test_sql_by_cci` 는 Chronicle이 수집하지 않는 suite이다. 그래서 history가 없다.
- 보조 증거 `cubrid-tc-health pr 9311 --no-fallback` (캐시된 스냅샷): 두 shell 실패를 모두 strict flaky, `pr_unrelated` 로 분류하고 `FORCE_MERGE` 를 권한다. 이 결과는 merge-base 비교가 아니며 `report_mode` 를 바꾸지 않는다.
- 이력이 있다고 해서 원인이 같다는 것은 증명되지 않는다. CI 요구 사항도 면제되지 않는다.

## JIRA 중복 확인

`cubrid-jira-dup candidate-find --json` 을 세 묶음 모두에 실행했다.

| 묶음 | 상위 후보 | 판단 |
| --- | --- | --- |
| `cbrd_27923` 판정 2 | CBRD-28871, CBRD-28883 (다른 TC) | 이미 `cubrid-tcr` 에서 CBRD-27923과 `suspected` 로 연결되어 있다. 새 이슈는 필요하지 않다. |
| `cbrd_23990_qcache_overflow` | CBRD-28883 (Confirmed) | 같은 증상이다. 이미 `tracks` 로 연결되어 있다. |
| `sql_by_cci` 57건 | CBRD-28013 (Resolved, feature/oos-merge의 sql_by_cci 57건 추적), CBRD-28924 (Open, EUC-KR 인덱스 분리자) | 같은 증상의 열린 이슈는 찾지 못했다. 승인된 `known_job` 규칙이 이미 develop 공통 실패로 다루므로 새 버그 후보로 올리지 않는다. 규칙에 추적 이슈가 없는 것은 별도 정리 과제이다. |

## Rerun 판단

- `split.meta`: `test_shell`, `test_sql_by_cci` 모두 `rerun_short=0`, `rerun_unrun=0` 이다. 두 suite 모두 `held` marker가 없다(HTTP 404).
- `/run rerun 50005029645` 은 원래 run의 testcase 커밋을 쓴다. 그래서 `cbrd_27923` 판정 2는 다시 실패하고, `test_shell` 은 green이 될 수 없다. `test_sql_by_cci` 57건도 develop 공통 실패라서 다시 실패한다.
- 자동 rerun 조건(모든 실패가 `known` 규칙, 검증된 flaky 이력, 또는 죽은 shard로 설명됨)을 만족하지 않는다. 두 shell 실패는 `no_match`, sql_by_cci는 `known_job` 이다.

## `cubrid-tcr` 기록과 제안

- 기록하지 못함: `cubrid-tcr 0.2.1` 의 `check --ci-attempt` 는 `cubrid-ci 0.2.0` 의 summary schema 4를 읽지 못하고 exit 2로 끝났다(`this cubrid-tcr reads 2, 3`). 그래서 `--record` 로 occurrence에 signature를 붙이지 못했다. 대신 `check --case ... --stack-file message.txt` 로 59건을 하나씩 확인했다(failure-tracker #109).
- 새 signature, link, note: 없음. 두 shell 증상에는 signature나 이슈 연결이 이미 있다.
- 사용자 승인이 필요한 규칙 제안(쓰지 않음, PR #9275 분석의 제안과 같음):
  - `cbrd-27923-2-double-default-known`: signature `cbrd-27923-2-double-default`, issue CBRD-27923. private-ex #5871 병합 시 폐기.
  - `cbrd-28883-qcache-overflow-known`: issue CBRD-28883. `not_covered`: qcache/plandump 목록 차이 외의 증상, core 또는 server crash.

## 조치

1. private-ex #5871 병합 뒤 새 `/run shell` 을 `cubrid-ci-trigger` 로 실행한다. 그러면 `cbrd_27923` 판정 2가 사라질 것으로 예상한다.
2. 그 전에 병합하려면 리뷰 통과 뒤 force-merge 경로를 검토한다(`cubrid-tc-health` 캐시: `all_pr_unrelated`, `FORCE_MERGE`). `test_sql_by_cci` 57건은 develop 공통 실패이다.
3. 위 `cubrid-tcr rule add` 제안을 승인할지 결정한다.
4. 도구 정비(별도 작업): `cubrid-tcr` 의 summary v4 지원(failure-tracker #109), `~/.cargo/bin` 이 agent PATH에 없는 문제(failure-tracker #110), testtools CUBRIDQA-1693 수정(#793) 반영.

## Evidence files

- head 관측: `.../pr-9311/1107f595d3def3dcfe6e9194fab514ef2747458d/observations/20261217T093301.868802531Z-1485565-0/result.json`
- 검증된 summary: `.../pr-9311/1107f595d3def3dcfe6e9194fab514ef2747458d/providers/github-actions/runs/50005029645/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- 실패 메시지와 diff: 같은 경로의 `test_shell/failures/*/`, `test_sql_by_cci/failures/*/`
- 비교 대상 bundle: `.../pr-9275/bbc320accdddf805af7932fe3006f99b17ef228f/providers/github-actions/runs/50002566468/attempts/1/test_sql_by_cci/`
- 분석 작업 파일(보존하지 않는 임시 파일): `~/.local/state/cubrid-pr-flow/runs/analyze-9311-280/` (`status.json`, `result.json`, `verify.json`, `assessment.json`, `base-result.json`, `base-verify.json`, `tcr/`, `tcc-hist-*.json`, `tch-*.json`, `jdup-*.json`)
