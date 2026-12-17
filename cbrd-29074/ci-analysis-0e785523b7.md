# CBRD-29074 / PR #9311 CI 분석 (head `0e785523b7`, run 50045009377)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 testtools 결함(CUBRIDQA-1693)으로 `collection_failed` 가 되어 `report_mode` 가 `warning` 이다. merge-base(`a121b471cc`)와 tested base(`54147d8ecf`)에도 gha-ci 결과가 없다. 아래 실패 목록은 검증된 `test_shell`, `test_sql_by_cci` summary에서 읽은 것이다. 회귀 판정이 아니라 참고용 관찰이다.

## 요약

- 대상: [CUBRID/cubrid#9311](https://github.com/CUBRID/cubrid/pull/9311) `[CBRD-29074] Fix integer overflow in OOS stub offset bounds checks`, head `0e785523b71adc9907b6246d9125a8c1950d3fba`, run [50045009377](https://github.com/CUBRID/cubrid/actions/runs/50045009377) attempt 1. cubrid-ci-watch 요청 289.
- 빨간 suite: `test_shell` (실패 1), `test_sql_by_cci` (실패 57). `test_medium` 은 975/975 통과했다. `test_sql` 은 CI에서 SUCCESS이지만 수집 검증에 실패했다.
- 관찰: 58건 모두 이 PR과 관계없는 기존 실패의 증상과 맞는다.
  - `cbrd_27923.sh` 판정 2: 출력의 `t17.d2` DOUBLE DEFAULT가 `1.0045050792914373e+10` 이고 answer는 `...371e+10` 이다. 등록된 signature `cbrd-27923-2-double-default` 와 정확히 같다. Chronicle에는 FAIL 199건, PASS 5건이 있다. 2026-12-16부터 PR 117개에서 계속 실패한다. TC 수정 PR private-ex #5871은 아직 OPEN(Draft)이다.
  - `test_sql_by_cci` 57건: 오늘 다른 PR 5개의 run과 이 PR의 이전 head run 50005029645에서 실패 목록이 같다. 57건 모두 diff가 바이트 단위로 같다. `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` (`known_job`)이 적용된다.
- 이전 head(`1107f595d3`, run 50005029645)에서 실패한 `cbrd_23990_qcache_overflow.sh` (CBRD-28883, 간헐 실패)는 이번 run에서 실패하지 않았다.
- 이 PR의 변경 파일은 `src/storage/heap_file.c`, `src/storage/heap_oos.cpp`, `unit_tests/oos/test_oos_boundaries.cpp` 이다. 이 변경은 CDC DDL 문자열이나 CCI 문자셋 변환과 관계가 없어 보인다. 이것은 추론이다. 위 비교 근거는 정확한 merge-base 비교가 아니다.
- 다음 조치: private-ex #5871 병합 뒤 새 `/run` 을 실행한다. 또는 리뷰 통과 뒤 force-merge 경로를 검토한다. `/run rerun` 은 `test_shell` 을 green으로 만들 수 없다(아래 "Rerun 판단").

## CI 스냅샷

| Suite | CI 상태 | 수집 상태 | summary | 계획/실행 | 통과 | 실패 | 오류 | skip |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | completed | validated | 975/975 | 975 | 0 | 0 | 0 |
| `test_sql` | SUCCESS | `collection_failed` | absent | – | – | – | – | – |
| `test_shell` | FAILURE | completed | validated | 3951/3921 | 3920 | 1 | 0 | 30 |
| `test_sql_by_cci` | FAILURE | completed | validated | 18239/18239 | 18182 | 57 | 0 | 0 |

모든 suite는 run 50045009377 attempt 1(event `issue_comment`)이다. `test_sql_by_cci` 는 PR head에 `gha-ci: test_sql_by_cci` status가 있어서 포함했다. status 보고 시각: test_medium 11:52:54Z, test_sql_by_cci 12:02:38Z, test_sql 12:08:30Z, test_shell 12:31:36Z.

## 증거 범위

- 수집기: `cubrid-ci 0.2.0 (0ccbb00bee57, release)`. head 수집 시작 2026-12-17T12:32Z. exit 4(`test_sql` integrity 오류). `verify` exit 3: `identity=established`, `observation=incomplete`, `manifest=validated`, `requested_summaries=partial`, `result_matches_observation=true`, `requested_suites_reconciled=true`. `report_mode.py` 결과(baseline `unavailable` 반영 후): `{"mode":"warning","regression_conclusions_allowed":false,"comparison_scope":"none"}`.
- 관측 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9311/0e785523b71adc9907b6246d9125a8c1950d3fba/observations/20261217T123252.585926140Z-1023710-0`
- 테스트된 엔진: merge `3ab0ac51e0` = head `0e785523b7` + develop `54147d8ecf`. `54147d8ecf` 는 merge base `a121b471cc` 보다 develop commit 7개 앞이다(GitHub compare `ahead_by=7`).
- testcase 리비전:
  - `cubrid-testcases` (`tc/pr-9311`): merge `d6ebb604e4` = head `beb52348d4` + base `a1f445f8c3` (`pin 54147d8ecf follow`).
  - `cubrid-testcases-private-ex` (`tc/pr-9311`): merge `dae4761ca3` = head `88d190a3cd` + base `591fc2c8d9`. merge commit은 로컬에 없다. 두 부모의 `cbrd_27923.answer` 가 같은 blob `d485577aa6` 이므로, 이 파일의 내용은 정확하다.
  - testtools `01c8d8f613` (develop).
- `test_sql` 진단: `result identity mismatch: shard 01 JUnit omits 17 testcases that summary_info reports (summary_info 3560/0/0, JUnit 3543/0/0 passed/failed/skipped)`. 빠진 17건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래(cbrd-27500, 27556, 27584, 27633, 27634, 27927)에 있다. [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693) 증상이다. 수정 [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)은 아직 반영되지 않았다. 이전 head run에서도 같은 17건으로 같은 오류가 났다.
- `summary_info` 기준으로 `test_sql` 실패는 0건이지만, 이 수치는 검증되지 않았다.

## 실패 목록 (검증된 suite만)

| Suite | Testcase | 관찰된 증상 | baseline | tcr verdict | 연결 이슈 | PR 관련성 | 확신도 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `test_shell` | `shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh` (shard 08) | `cbrd_27923-2 : NOK`, `diff cbrd_27923.answer cdc.log failed`. T15 `CREATE TABLE [dba].[t17]` 줄에서 `[d2] DOUBLE DEFAULT` 가 answer `1.0045050792914371e+10`, 출력 `1.0045050792914373e+10` | uncomparable | `no_match` (signature `cbrd-27923-2-double-default` 있음, 규칙 없음) | CBRD-27923 (Handover, suspected) | unlikely | 높음 |
| `test_sql_by_cci` | 57건 (아래 목록) | euckr 등 비ASCII 문자열이 CCI 출력에서 깨진다. 예: `bug_bts_17953.sql` 의 `to_char(9999.99, type_char)` 결과에서 전각 공백이 깨진 바이트로 나온다 | uncomparable (다른 PR 6개 run과 동일) | `known_job` (`sql-by-cci-every-branch-20270108`) | 없음 (규칙에 추적 이슈 없음) | unlikely | 높음 |

집계: head 실패 58 = shell 1 + sql_by_cci 57. `also_observed_on_base` 0, `additional_on_head` 0, `uncomparable` 58, `base_only` 0 (merge-base 증거 없음).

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

- 관찰: `message.txt` 348행과 350행이 answer와 출력의 T15 줄 전체를 보여 준다. 차이는 `[d2] DOUBLE DEFAULT` 값 하나이다(answer `1.0045050792914371e+10`, 출력 `1.0045050792914373e+10`). 이것은 `cubrid-tcr` signature `cbrd-27923-2-double-default` 의 label과 같다.
- 관찰: tested testcase의 두 부모(`88d190a3cd`, `591fc2c8d9`)는 같은 answer blob `d485577aa6` 을 가지며, 둘 다 `...371e+10` 이다.
- 관찰: Chronicle에는 FAIL 199건, PASS 5건이 있다. 처음 실패는 2026-12-16 04:41Z(PR #9184)이다. 그 뒤 서로 다른 PR 117개와 PR 없는 run 22건에서 실패한다. PASS 5건은 PR #9056 run 2건(2026-12-09, TC 추가 전 엔진 PR), PR #9244 run 49979219975, PR #9247 run 49979729229이다. 이 PR의 이전 head run 50005029645(shard 44)에서도 같은 판정이 실패했다.
- 관찰: `cubrid-tcr` note 697은 answer가 CBRD-28060(#8525) 이전 엔진의 DOUBLE 기본값을 담고 있다고 기록한다. 수정 TC PR [cubrid-testcases-private-ex#5871](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5871)은 OPEN, Draft이다(2026-12-17 확인).
- 추론: 이 PR과 관계없는, develop 공통 answer 문제이다. 간헐 실패가 아니라 결정적 실패이다.
- 미확인: PASS 5건이 왜 통과했는지는 확인하지 않았다.
- 반증: #5871 병합 뒤 새 `/run` 에서도 이 PR에서만 판정 2가 실패하면 추론이 틀린 것이다.

### `test_sql_by_cci` 57건

- 관찰: 로컬에 보관된 오늘의 sql_by_cci bundle 6개와 실패 목록이 57건 모두 같다(차이 0건).

  | PR | run | tested engine base | testcase merge |
  | --- | --- | --- | --- |
  | #9311 (이전 head `1107f595d3`) | 50005029645 | `a121b471cc` | `dc91381b7a` |
  | #9275 | 50002566468 | `a121b471cc` | `dc99c85f17` |
  | #8848 | 50006937153 | `3d41155f12` | `3200aa5265` |
  | #9316 | 50010844967 | `3d41155f12` | `978068b7b3` |
  | #9314 | 50012365955 | `3d41155f12` | `80bd300111` |
  | #9305 | 50017588249 | `3d41155f12` | `da3769cc73` |

- 관찰: run 50005029645 및 50002566468과 비교하면 `diff.txt` 57건이 모두 바이트 단위로 같다. 이 비교 bundle들은 이번 분석에서 다시 `verify` 하지 않았다.
- 관찰: 같은 run의 CSQL `test_sql` 은 CI에서 SUCCESS이다(검증되지 않음).
- 관찰: `cubrid-tcr` 규칙 `sql-by-cci-every-branch-20270108` 은 `known_job` 이고 2027-01-08에 만료된다. `not_covered` 는 "test_sql and other suites"이다. 이 suite의 이 증상은 제외하지 않는다.
- 추론: 브랜치와 관계없는 sql_by_cci 공통 실패이며 이 PR과 관계없다.
- 반증: 같은 develop base의 다른 PR에서 이 57건이 통과하면 추론이 틀린 것이다.

## Baseline 비교

- `cubrid-ci collect-base`: exit 3. `verify`: exit 3, `baseline=unavailable`. pin: head `0e785523b7`, target `develop` tip `a121b471cc`, merge base `a121b471cc` (관측 2026-12-17T12:34:25Z). 네 suite 모두 `not_observed` 이다. 탐색 범위: exact-commit status와 check run 전체 페이지. repository 전체 workflow 검색은 하지 않았다.
- tested base: `cubrid-ci collect-commit 54147d8ecf` 도 exit 3이다. 네 suite 모두 `not_observed` 이므로 tested base 비교도 할 수 없다.
- 정확한 merge-base 비교는 할 수 없다. 위의 다른 PR bundle 비교는 참고용이며, 회귀 판정을 대신하지 않는다.

## Testcase history

- 도구: `cubrid-tcc 0.3.0`. `sync-data --run 50045009377 --suite test_shell --revisit-limit 0` 은 exit 0이다(`inserted_snapshots` 0, `partial_snapshots` 50, `unavailable_files` 61, `missing_remaining` 3452).
- 질의: `cubrid-tcc history shell/_06_issues/_26_2h/cbrd_27923/cases/cbrd_27923.sh --suite test_shell --json`. `history_result=SEEN_BEFORE`. 현재 occurrence는 425865(run 50045009377, shard 08, FAIL)이다. 엔진 `3ab0ac51e0` 과 맞는다. `testcase_sha` 는 Chronicle에서 비어 있다.
- `cubrid-tcr` history 상태: `status=UNKNOWN`, `freshness=FRESH`, discovery through 2026-12-17T12:00:04Z. `sync_hint` 로 `--since 2026-12-11T06:35:27Z --until 2026-12-17T11:53:48Z --suite shell` 구간이 비어 있다고 알렸다. 이 분석에서는 실행하지 않았다.
- `test_sql_by_cci` 는 Chronicle이 수집하지 않는 suite이다(`UNSUPPORTED_SUITE`). 그래서 history가 없다.
- 보조 증거 `cubrid-tc-health pr 9311 --no-fallback --json` (캐시된 스냅샷, 2026-12-17T12:32:29Z): shell 실패 1건을 `flaky` 로, `all_pr_unrelated=true` 로 분류하고 `FORCE_MERGE` 를 권한다. 이 suite에는 sql_by_cci가 없다. Chronicle의 199/204 실패는 간헐 실패가 아니라 결정적 실패를 보여 준다. 그래서 이 보고서는 `flaky` 분류를 쓰지 않는다. 이 결과는 merge-base 비교가 아니며 `report_mode` 를 바꾸지 않는다.
- 이력이 있다고 해서 원인이 같다는 것은 증명되지 않는다. CI 요구 사항도 면제되지 않는다.

## JIRA 중복 확인

`cubrid-jira-dup candidate-find --json` 을 두 묶음에 실행했다.

| 묶음 | 상위 후보 | 판단 |
| --- | --- | --- |
| `cbrd_27923` 판정 2 | CBRD-28882 (Resolved, 다른 TC의 DOUBLE 출력), CBRD-28755 (Develop, CDC ALTER 순서) | 같은 증상의 다른 이슈는 없다. 이미 `cubrid-tcr` 에서 CBRD-27923과 `suspected` 로 연결되어 있고 TC 수정 PR이 있다. 새 이슈는 필요하지 않다. |
| `sql_by_cci` 57건 | CBRD-28013 (Resolved, feature/oos-merge의 sql_by_cci 57건 추적) | 같은 57건 묶음을 추적한 이슈이다. 승인된 `known_job` 규칙이 이미 공통 실패로 다룬다. 새 버그 후보로 올리지 않는다. 규칙에 추적 이슈가 없는 것은 별도 정리 과제이다. |

## Rerun 판단

- `split.meta`: `test_shell`, `test_sql_by_cci` 모두 `rerun_short=0`, `rerun_unrun=0` 이다. 이 run의 GitHub artifact 목록은 비어 있다(`total_count=0`). 그래서 `held` artifact도 없다. evidence 서버의 `held` marker는 확인하지 않았다.
- `/run rerun 50045009377` 은 원래 run의 testcase 커밋을 쓴다. 그래서 `cbrd_27923` 판정 2는 다시 실패하고, `test_shell` 은 green이 될 수 없다. `test_sql_by_cci` 57건도 공통 실패라서 다시 실패한다.
- 자동 rerun 조건(모든 실패가 `known` 규칙, 검증된 flaky 이력, 또는 죽은 shard로 설명됨)을 만족하지 않는다. shell 실패는 `no_match` 이고 결정적 실패이다. sql_by_cci는 `known_job` 이다.

## `cubrid-tcr` 기록과 제안

- 기록하지 못함: `cubrid-tcr 0.2.1` 의 `check --ci-attempt` 는 `cubrid-ci 0.2.0` 의 summary schema 4를 읽지 못하고 exit 2로 끝났다(`this cubrid-tcr reads 2, 3`). 그래서 `--record` 로 occurrence에 signature를 붙이지 못했다. 대신 `check --case ... --stack-file message.txt` 로 58건을 하나씩 확인했다.
- 새 signature, link, note: 없음. shell 증상에는 signature와 이슈 연결이 이미 있다. 따라서 `cubrid-tc-health refresh` 도 실행하지 않았다.
- 사용자 승인이 필요한 규칙 제안(쓰지 않음, 요청 280 보고서의 제안과 같음):
  - `cbrd-27923-2-double-default-known`: signature `cbrd-27923-2-double-default`, issue CBRD-27923. private-ex #5871 병합 시 폐기. `not_covered`: 판정 2의 `t17.d2` DOUBLE DEFAULT 값 차이 외의 증상, 다른 판정의 NOK.

## 조치

1. private-ex #5871 병합 뒤 새 `/run shell` 을 `cubrid-ci-trigger` 로 실행한다. 그러면 `cbrd_27923` 판정 2가 사라질 것으로 예상한다.
2. 그 전에 병합하려면 리뷰 통과 뒤 force-merge 경로를 검토한다(`cubrid-tc-health` 캐시: `all_pr_unrelated`, `FORCE_MERGE`). `test_sql_by_cci` 57건은 공통 실패이다.
3. 위 `cubrid-tcr rule add` 제안을 승인할지 결정한다.
4. 도구 정비(별도 작업): `cubrid-tcr` 의 summary v4 지원, `~/.cargo/bin` 이 agent PATH에 없는 문제, testtools CUBRIDQA-1693 수정(#793) 반영. 이 세 가지는 요청 280 분석에서도 기록했다.

## Evidence files

- head 관측: `.../pr-9311/0e785523b71adc9907b6246d9125a8c1950d3fba/observations/20261217T123252.585926140Z-1023710-0/result.json`
- 검증된 summary: `.../pr-9311/0e785523b71adc9907b6246d9125a8c1950d3fba/providers/github-actions/runs/50045009377/attempts/1/{test_medium,test_shell,test_sql_by_cci}/summary.json`
- 실패 메시지와 diff: 같은 경로의 `test_shell/failures/*/`, `test_sql_by_cci/failures/*/`
- 비교 대상 bundle: `.../pr-9311/1107f595d3def3dcfe6e9194fab514ef2747458d/providers/github-actions/runs/50005029645/attempts/1/test_sql_by_cci/`, `.../pr-9275/bbc320accdddf805af7932fe3006f99b17ef228f/providers/github-actions/runs/50002566468/attempts/1/test_sql_by_cci/`
- `...` 는 `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid` 이다.
- 분석 작업 파일(보존하지 않는 임시 파일): `/tmp/ci9311/` (`status.json`, `result.json`, `verify.json`, `assessment.json`, `base-result.json`, `base-verify.json`, `tbase-*.json`, `tcr-shell-case.json`, `tcr-cci/`, `tcc-hist-27923.json`, `tch-pr.json`, `jd-*.json`)
