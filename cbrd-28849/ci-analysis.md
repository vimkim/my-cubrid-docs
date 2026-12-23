# CBRD-28849 CI 분석: PR #9439 gha-ci run 51272632276 (경고 보고서)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** `test_sql` 수집이 실패했고 merge base와 tested base에는 gha-ci 결과가 없어 `report_mode` 가 `warning` 이다. 아래 실패 설명은 검증된 `test_shell` summary의 관찰과, 과거 이력에 근거한 추론이다.

## Summary

- 결과: 필수 검사 중 `test_shell` 만 FAILURE이다. `test_medium`, `test_sql`, `test_sql_by_cci`(선택), 두 빌드, `Check TC PRs` 는 SUCCESS이다.
- 실패는 2건이다. 둘 다 이미 Confirmed 상태의 flaky TC 이슈가 있고 증상도 같다. 이 PR과의 관계는 `unlikely` 로 본다.
  - `check_option.sh` 판정 62: [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871)
  - `bug_bts_8907.sh` 판정 2: [CBRD-28587](https://jira.cubrid.org/browse/CBRD-28587)
- 새 버그 후보는 없다. 이 PR이 더한 `cbrd_28849.sh` 는 shard 47에서 통과했다.
- 자동 rerun은 권하지 않는다. [코드 리뷰](code-review.md)의 차단 항목 3건(SC-1, T-1, T-2)을 고치면 head가 바뀌므로 이 head의 rerun은 쓸모가 없다.
- 다음 행동: 리뷰의 차단 항목을 고쳐 push하고, 새 head에서 `/run all` 을 돌린다.

## Identity

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#9439](https://github.com/CUBRID/cubrid/pull/9439) (draft, base `develop`) |
| PR head | `f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f` |
| merge base (수집 시점의 develop 끝과 같음) | `f197186658fa3183070c1b6a51b5fe70bae74c9a` |
| 시험한 엔진 | `876837dbb7bc22b6ed90b83a312e7578fc1aaaec` (head + develop `683b9d6af7983b1ed502048872ed40e1436e825f` 임시 병합) |
| private-ex testcase | `ffeb9e9c6b197eecfb7eff88cd8b96aac159958f` (`tc/pr-9439` `58e1a57edf` + develop `9656dc6e3e`) |
| 공개 testcase | `f47ca054612c25828342b59ef785f01a1b00b918` (`tc/pr-9439` `fa89db7a20` + develop `bebd9d6213`) |
| testtools | `develop` `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` |
| run | [51272632276](https://github.com/CUBRID/cubrid/actions/runs/51272632276) attempt 1, `cubrid-ci-watch` 요청 333 |
| 수집 | `cubrid-ci 0.2.0 (86a083ee9cb2, release)`, 2026-12-23T08:29:17Z |
| 관측 | `20261223T082904.005935456Z-2825985-0` |

## Suite states

| Suite | GitHub 상태 | 수집 상태 | summary | 건수 |
| --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | `completed` | `validated` | 975 실행, 975 통과 |
| `test_sql` | SUCCESS | `collection_failed` | 없음 | 검증된 건수 없음 |
| `test_shell` | FAILURE | `completed` | `validated` | 4030 계획, 4000 실행, 3998 통과, 2 실패, 30 건너뜀 |
| `test_sql_by_cci` | SUCCESS | `completed` | `validated` | 18302 실행, 18302 통과 |

`collect` exit 4, `verify` exit 3. assessment는 `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial` 이다.

### Acquisition ledger

모든 shard가 `retained` 이다: medium 1개, shell 50개, sql 10개, sql_by_cci 10개. `failed` 와 `not_attempted` 는 없다. 바이너리 예산 536870912바이트 중 0바이트를 썼다.

### `test_sql` 수집 실패

- 진단: `shard 01 JUnit omits 18 testcases that summary_info reports (summary_info 3561/0/0, JUnit 3543/0/0)`. 빠진 18건은 모두 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래에 있다.
- 이 진단 문구는 CTP가 중첩된 SQL 분류를 JUnit에 쓰지 않는 도구 결함 [CUBRIDQA-1693](https://jira.cubrid.org/browse/CUBRIDQA-1693)의 증상이다. 수정 [cubrid-testtools#793](https://github.com/CUBRID/cubrid-testtools/pull/793)은 아직 OPEN이다.
- 참고(검증되지 않은 원본): shard 10개의 `summary_info` 는 모두 실패 0건이고, GitHub 상태도 SUCCESS이다.

## Baseline

- merge base `f197186658`: `collect-base` exit 3, 네 suite 모두 `not_observed`. baseline은 `unavailable` 이다.
- tested base `683b9d6af7`: `collect-commit` exit 3, 네 suite 모두 `not_observed`.
- 따라서 실패 2건은 모두 `uncomparable` 이다. `also_observed_on_base` 0, `additional_on_head` 0, `base_only` 는 알 수 없다.

## Failure inventory (`test_shell`)

| Shard | Testcase | 증상 | `cubrid-tcr` | 분류 | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- | --- |
| 00 | `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | 판정 62만 NOK (63개 중) | `no_match` (규칙 없음). signature `check-option-62-fetchers-ddl` 일치, CBRD-28871 `tracks` | flaky TC | `unlikely` | 높음 |
| 14 | `shell/_06_issues/_12_2h/bug_bts_8907/cases/bug_bts_8907.sh` | 판정 2만 NOK (5개 중) | `no_match` (규칙 없음). signature `bug_bts_8907-reconnect-window-224` 일치, CBRD-28587 `tracks` | flaky TC | `unlikely` | 높음 |

병합된 testcase 커밋은 로컬에 없다. 두 TC 스크립트는 병합의 두 부모에서 blob이 같다(`8dfce6074`, `6163ca090a`).

이 PR의 엔진 변경은 볼륨 추가와 포맷, DWB 동기화, `pgbuf_rv_flush_page ()` 에 한정된다. `unloaddb`, 잠금, CCI, 브로커, CAS 코드는 바꾸지 않는다.

### `check_option.sh` 판정 62

- 관찰: DDL의 SCH_M 대기, 종료 코드 0, 두 클래스의 1,000,000행 unload, fetcher 수 검사를 모두 통과했다. 마지막 `[ ddl_tbl_d1.rc -nt dd.rc -o ddl_tbl_d2.rc -nt dd.rc ]` 에서만 실패했다. 세 종료 코드 파일은 같은 1초 대기 구간에 기록되었다.
- 추론: CBRD-28871에 적힌 종료 코드 파일 시각 비교의 경쟁 상태와 같은 증상이다. NOK 문구는 "a hang, an error, or rows missing"이지만 실제로는 셋 다 일어나지 않았다.
- 모르는 것: 잠금 해제 시점이 엔진에서 어긋났는지는 CBRD-28871의 확인 사항으로 남아 있다.
- 반증 조건: 이 PR 엔진에서만 반복 재현되고 같은 TC의 develop 엔진에서는 재현되지 않으면 틀렸다.
- 다음 행동: CBRD-28871의 처리를 따른다.

### `bug_bts_8907.sh` 판정 2

- 관찰: 서버 중단과 재시작은 모두 `success` 이다. 클라이언트는 `cci_execute` -4, `cci_prepare` -111을 한 번씩 받은 뒤 끝까지 -224(`ER_OBJ_NO_CONNECT`)만 받았다. TC가 요구하는 "-677 뒤 prepare 성공"이 없어 NOK가 되었다. core 검사(판정 3, 4)는 OK이다.
- 추론: CBRD-28587에 적힌 재연결 지연과 같은 증상이다.
- 모르는 것: 재연결이 늦은 것이 엔진/CAS 문제인지 TC의 10초 대기가 짧은 것인지는 CBRD-28587에서 아직 정해지지 않았다.
- 반증 조건: 이 PR 엔진에서만 실패율이 develop(약 1~2%)보다 뚜렷하게 높으면 틀렸다.
- 다음 행동: CBRD-28587의 처리를 따른다.

## Testcase history

`cubrid-tcc 0.3.0`. 이 run의 `test_shell` 을 `sync-data --run` 으로 색인한 뒤 `history` 를 조회했다.

| TC | 선택한 실행 | FAIL / PASS (전체 색인) | 실패한 run/shard와 PR | 같은 엔진과 같은 TC 커밋에서 PASS와 FAIL이 함께 나온 엔진 |
| --- | --- | --- | --- | --- |
| `check_option.sh` | 477821 | 150 / 3517 | 133개, PR 90개 | 4개. 이 중 `eebb974a0b`(PR #9058)와 `cfe3f15c21`(PR #9196)은 CBRD-28871에 적힌 판정 62 실패이다 |
| `bug_bts_8907.sh` | 477835 | 61 / 3720 | 49개, PR 33개 | 8개 |

- 증상 비교: 보존된 원본을 읽어 이 run을 포함한 최근 실패 run 9개씩을 비교했다.
  - `check_option.sh`: 9개 모두 판정 62가 마지막 `-nt` 검사에서 실패했다. 예: 실행 477773(PR #9436), 477602(PR #9424), 477362(PR #9431), 476082(PR #9408).
  - `bug_bts_8907.sh`: 9개 모두 판정 2 NOK이다. 이 run을 포함한 7개에 -224 반복이 있다. 나머지 2개(PR #7837의 run 50468642537, 50516893731)에는 -224가 없다.
- `check_option.sh` 의 실패가 늘고 있다. 원인을 가리지 않은 run/shard 기준으로 2026-12-14에는 105개 중 1개, 12-22에는 112개 중 20개, 12-23에는 54개 중 19개(하루가 끝나기 전)가 실패했다. 늘어난 이유는 알 수 없다.
- 한계: FAIL/PASS는 스냅샷 기준이라 같은 run이 두 번 세어질 수 있다. 최근 실행에는 testcase SHA가 비어 있다. `cubrid-tcr` 가 2026-12-11 ~ 2026-12-23 구간의 색인 공백을 알렸지만 채우지 않았다.
- 참고(캐시된 스냅샷): `cubrid-tc-health` 는 두 TC를 모두 `flaky`(strict)로 분류한다.
- 중복 확인: `cubrid-jira-dup candidate-find --json` 의 1순위 후보는 각각 CBRD-28871과 CBRD-28587이다. 색인은 2026-12-23T08:36:15Z에 동기화되었다.

반복 이력은 같은 원인을 증명하지 않으며 CI 요구 사항을 면제하지 않는다.

## Rerun 판단

- `/run rerun` 을 막는 조건은 보이지 않는다: 같은 head, `failed.list` 2건, `rerun_short=0`, `rerun_gone=0`, 죽은 shard 없음, `held` 기록 없음.
- 그래도 `auto_rerun` 은 `false` 로 둔다.
  - 코드 리뷰의 차단 항목 때문에 head가 곧 바뀐다.
  - 개인 CI 정책은 PR과 무관한 flaky 실패의 자동 rerun을 head당 0회로 둔다.
  - `report_mode` 가 `warning` 이라 실패 원인을 확정할 수 없다.

## `cubrid-tcr` 기록과 규칙 제안

- 기록: `check --record` 로 두 실패를 기존 signature에 연결했다. `check_option.sh` 에 실패 증가를 적은 note를 더했다.
- 규칙 제안 2건은 dry run만 했다. 승인 전에는 적용되지 않는다.
  - `check-option-62-cbrd-28871`: signature `check-option-62-fetchers-ddl`, 이슈 CBRD-28871
  - `bug_bts_8907-cbrd-28587`: signature `bug_bts_8907-reconnect-window-224`, 이슈 CBRD-28587
- 주의: `check-option-62-fetchers-ddl` signature는 NOK 문구만 본다. 이 문구는 실제 hang, 오류, 행 누락에도 똑같이 나온다. 규칙을 승인하면 그런 실패도 `known` 이 될 수 있으므로 signature를 먼저 좁히는 편이 안전하다.

## Actions

1. 코드 리뷰의 SC-1, T-1, T-2를 고쳐 push하고 새 head에서 `/run all` 을 돌린다.
2. CBRD-28871을 우선 처리하도록 담당자에게 알릴지 정한다. 최근 실패가 크게 늘었다.
3. 위 규칙 제안 2건의 승인 여부를 정한다.
4. cubrid-testtools#793이 병합되면 `test_sql` 증거를 검증할 수 있다.

## Evidence files

기준 디렉터리: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9439/f1da81f7c4cfb8c33b826bf8ccd1d723ccf1db4f/`

- `observations/20261223T082904.005935456Z-2825985-0/result.json`: 수집 기록과 진단
- `providers/github-actions/runs/51272632276/attempts/1/test_shell/summary.json`: 검증된 shell summary
- `.../test_shell/failures/shell_39_fig_cake_cbrd_25282_check_option_cases_check_option_sh-4e2b895432/message.txt`
- `.../test_shell/failures/shell_06_issues_12_2h_bug_bts_8907_cases_bug_bts_8907_sh-0e7a776ddd/message.txt`
