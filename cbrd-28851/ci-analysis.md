# CBRD-28851 CI 분석: PR #9437 gha-ci run 51258864433 (경고 보고서)

> **이 스냅샷으로는 회귀 여부나 근본 원인을 결론 내릴 수 없다.** 증거 서버 연결 오류로 `test_shell`, `test_sql`, `test_sql_by_cci` 의 검증된 summary가 없어 `report_mode` 가 `warning` 이다. merge base와 tested base에는 gha-ci 결과가 없다. 아래 실패 설명은 CI 서버의 원본 파일을 따로 읽은 참고용 관찰이다.

## Summary

- 결과: 필수 검사 중 `test_shell` 만 FAILURE이다. `test_medium`, `test_sql`, `test_sql_by_cci`(선택), 두 빌드, `Check TC PRs` 는 SUCCESS이다.
- 원본 기준 실패는 2건이다. 둘 다 이 PR과의 관계를 `unlikely` 로 본다.
  - `check_option.sh` 판정 62: 이미 [CBRD-28871](https://jira.cubrid.org/browse/CBRD-28871)(Confirmed, `[TC][flaky]`)이 다루는 증상과 같다.
  - `cbrd_24751.sh` 판정 5: 같은 증상이 이 PR 이전의 develop run에도 1회 있었다. 추적 이슈가 없어 새 이슈 후보로 올린다.
- 이 PR이 더한 `cbrd_28851.sh` 는 shard 45에서 통과했다(45.0초).
- 자동 rerun은 권하지 않는다. 승인된 `known` 규칙이 없고, `cbrd_24751` 은 새 이슈 후보이며, shell summary도 검증되지 않았다.
- 다음 행동: `cbrd_24751.sh` 판정 5를 triage하고 이슈로 등록할지 정한다.

## Identity

| 항목 | 값 |
| --- | --- |
| PR | [CUBRID/cubrid#9437](https://github.com/CUBRID/cubrid/pull/9437) (draft) |
| PR head | `111f5321f8e1a44339b33e8c593ccb19d4fff4df` |
| merge base | `286f64cb2345276f2456c0e5ab00f37977cd360d` |
| 시험한 엔진 | `17a45bf1dd4bd4b476fa75fe78d51b07cb9c6e1f` (head + develop `154f8f4736231394d1adb71a9ca2aa3291ab68d5` 임시 병합) |
| private-ex testcase | `f92735dcd0e1446cfb005854857a801395cdb549` (`tc/pr-9437` `529174f507` + develop `25ec28e000`) |
| 공개 testcase | `86227057a41f2ee4e6051d421a338b2ea76b1999` |
| testtools | `develop` `6c35bb21a7af4c588c1f6f913553e39ee1cb7ea3` |
| run | [51258864433](https://github.com/CUBRID/cubrid/actions/runs/51258864433) attempt 1, `cubrid-ci-watch` 요청 325 |
| 수집 | `cubrid-ci 0.2.0 (86a083ee9cb2, release)`, 2026-12-23T06:49:49Z |
| 관측 | `20261223T064840.655409234Z-2707778-0` |

엔진 변경은 `src/transaction/log_page_buffer.c` 의 `logpb_rename_all_volumes_files ()` 뿐이다(+14/-2). 시험한 base에서 이 함수를 부르는 곳은 `boot_sr.c:5048` 의 `xboot_soft_rename ()` 하나이다.

## Suite states

| Suite | GitHub 상태 | 수집 상태 | summary | 건수 |
| --- | --- | --- | --- | --- |
| `test_medium` | SUCCESS | `completed` | `validated` | 975 실행, 975 통과 |
| `test_sql` | SUCCESS | `collection_failed` | 없음 | 알 수 없음 |
| `test_shell` | FAILURE | `job_level_failure` | 없음 | 검증된 건수 없음 (원본은 아래 참고) |
| `test_sql_by_cci` | SUCCESS | `collection_failed` | 없음 | 알 수 없음 |

`collect` exit 5, `verify` exit 3. assessment는 `identity: established`, `observation: incomplete`, `manifest: validated`, `requested_summaries: partial` 이다.

### Acquisition ledger

| Suite | `retained` | `failed` | `not_attempted` |
| --- | --- | --- | --- |
| `test_medium` | 00 | - | - |
| `test_shell` | 00-06, 08, 10-39 | 07, 09 | 40-49 |
| `test_sql` | 00, 06, 08, 09 | 01-05, 07 | - |
| `test_sql_by_cci` | 00-04, 06-09 | 05 | - |

- 진단은 모두 `error sending request` 이다. 예: `GET http://192.168.1.48:30080/runs/51258864433/shell/shard/07/test_status.data`. 받은 바이트는 0이다.
- 몇 분 뒤 같은 shard 07 URL은 3회 모두 HTTP 200이었다. 일시적인 연결 오류로 추론한다. 테스트 실패의 증거는 아니다.
- 바이너리 예산 536870912바이트 중 0바이트를 썼다.
- 같은 head를 다른 세션이 다시 수집한 관측 `20261223T065601.278814094Z-3024090-0` 도 불완전하다. `test_sql/raw/github/collect.log` 가 `immutable evidence already exists with different content` 로 거부되었다. 그래서 단순 재수집으로는 검증된 증거를 얻지 못할 수 있다.

## Baseline

- merge base `286f64cb23`: `collect-base` exit 3, 네 suite 모두 `not_observed`, `verify` 결과 baseline은 `unavailable` 이다. GitHub commit status에도 gha-ci 항목이 없다. 이 결과는 두 번째 실행의 것이다. 첫 실행은 분석 쪽에서 건 110초 제한으로 중단되었다.
- tested base `154f8f4736`: `collect-commit` exit 3, 네 suite 모두 `not_observed`.
- 따라서 실패 2건은 모두 `uncomparable` 이다. `also_observed_on_base` 0, `additional_on_head` 0. `base_only` 는 알 수 없다.

## 원본 shell 증거 (검증되지 않은 별도 증거)

수집기가 summary를 만들지 못해 CI 서버의 원본을 읽기 전용으로 확인했다. 이 증거는 `report_mode` 를 올리지 않는다.

- 50개 shard 합계: 배정 4030, 실행 4000, 통과 3998, 실패 2, 건너뜀 30. 죽은 shard는 없다.
- `collect/failed.list` 는 아래 2건이다. `held` 는 비어 있고 `rerun_short=0` 이다.

| Shard | Testcase | 증상 | `cubrid-tcr` | PR 관계 | 신뢰도 |
| --- | --- | --- | --- | --- | --- |
| 02 | `shell/_39_fig_cake/cbrd_25282/check_option/cases/check_option.sh` | 판정 62만 NOK (63개 중) | `no_match` (signature와 CBRD-28871 연결은 있음, 규칙 없음) | `unlikely` | 높음 |
| 05 | `shell/_06_issues/_23_1h/cbrd_24751/cases/cbrd_24751.sh` | 판정 5만 NOK (7개 중) | `no_match` (연결된 이슈 없음) | `unlikely` | 중간 |

두 TC 파일은 private-ex 병합의 두 부모에서 blob이 같다(`8dfce6074`, `9158f0139`). 두 TC 모두 `renamedb`, `installdb`, `copydb` 를 부르지 않는다.

### `check_option.sh` 판정 62

- 관찰: DDL의 SCH_M 대기, 종료 코드 0, 1,000,000행 unload, fetcher 수 검사를 모두 통과했다. 마지막 `[ ddl_tbl_d1.rc -nt dd.rc -o ddl_tbl_d2.rc -nt dd.rc ]` 에서만 실패했다. 세 종료 코드 파일은 같은 1초 대기 구간에 기록되었다.
- 관찰: Chronicle에서 최근에 실패한 run 60개 중 이 run을 포함한 57개에 같은 판정 62 문구가 있다. 서로 관계없는 여러 PR에서 나왔다.
- 추론: CBRD-28871에 적힌 종료 코드 파일 시각 비교의 경쟁 상태와 같은 증상이다.
- 반증 조건: 이 PR 엔진에서만 반복 재현되고 develop 엔진에서는 재현되지 않으면 틀렸다.
- 다음 행동: CBRD-28871의 처리를 따른다.

### `cbrd_24751.sh` 판정 5

- 관찰: `cubrid heartbeat reload` 는 rc 0이고, 상태 출력도 node `master`, ping `SUCCESS` 이다. reload 뒤에 읽은 master 로그에 `reload. Success` 줄만 없다.
- 관찰: 이 TC는 Chronicle에서 2030회 통과했고 9개 run에서 실패했다. 판정 5 문구가 같은 이전 실패는 develop dispatch run [49831964694](https://github.com/CUBRID/cubrid/actions/runs/49831964694)(엔진 `9a89dff14a`, 2026-12-16) 1회이다.
- 관찰: run 47273077822(판정 3)와 49480577125(판정 1)의 NOK 문구에도 reload 결과 줄이 보이지 않는다. 나머지 실패는 증상이 다르거나 확인할 문구가 없다.
- 추론: 이 PR 이전부터 있던 간헐 실패로 보인다. 로그 줄이 빠지는 이유는 알 수 없다. TC의 로그 읽기 문제인지 `cub_master` 의 로그 기록 문제인지 구분하지 못했다. shard 05의 `ctp_log.tgz` 에는 master 로그가 없다.
- 반증 조건: 이 PR 엔진에서 실패율이 뚜렷이 높거나, 변경된 rename 경로가 이 TC에서 실행되면 틀렸다.
- 다음 행동: 실패할 때 master 로그 전체를 남기고 반복 실행해 원인을 가린다.

## 이력과 중복 확인

- `cubrid-tcc 0.3.0`: run 51258864433을 색인한 뒤 `history <case> --suite test_shell --json` 으로 조회했다. 현재 실패는 occurrence 474864(`check_option`), 474867(`cbrd_24751`)이다. 비교에 쓴 이전 실패는 414425이다. 현재 occurrence의 `testcase_sha` 는 비어 있다.
- 이력 범위: `cubrid-tcr` 의 history 상태는 `UNKNOWN` 이다. 2026-12-11~12-23 구간의 추가 동기화를 권하지만 실행하지 않았다.
- `cubrid-tc-health diagnose`(캐시된 스냅샷): `check_option` 은 strict flaky, `cbrd_24751` 은 lax flaky(최근 14일 실패 4, 통과 1278, 같은 커밋에서 통과한 기록 없음)이다.
- `cubrid-jira-dup candidate-find --json`: `check_option` 의 1순위는 CBRD-28871이다. `cbrd_24751` 은 같은 증상의 이슈가 없다. 가까운 후보인 [CBRD-29006](https://jira.cubrid.org/browse/CBRD-29006)(Resolved)은 ping 검사 중 heartbeat가 멈추는 문제이고, [CBRD-24751](https://jira.cubrid.org/browse/CBRD-24751)(Resolved)은 이 TC가 검증하는 원래 이슈이다.

## Rerun 판단

- `/run rerun 51258864433` 을 막는 조건은 원본에서 보이지 않는다(`held` 비어 있음, `rerun_short=0`, 같은 head).
- 자동 rerun 조건은 만족하지 않는다. `cubrid-tcr` 는 두 실패 모두 `no_match` 이고, `cbrd_24751` 은 새 이슈 후보이며, shell summary가 검증되지 않았다.
- 개인 정책도 같은 head의 PR 무관 flaky 실패를 자동으로 다시 돌리지 않는다. 리뷰가 끝나면 `/cubrid-pr-merge 9437` 의 force-merge 경로를 검토한다.

## `cubrid-tcr` 기록과 제안

- 추가한 signature: `cbrd-24751-5-reload-success-missing` (`cbrd_24751.sh`, shell).
- 추가한 note: `cbrd_24751.sh` 판정 5의 재발 run과 증상.
- shell summary가 없어 `check --ci-attempt --record` 는 실행하지 못했다. 그래서 이번 occurrence에는 signature가 붙지 않았다. `check --case --stack-file` 로 따로 확인했다.
- 승인이 필요한 규칙 제안(dry run만 실행): `cbrd-28871-check-option-62-known`, signature `check-option-62-fetchers-ddl`, issue CBRD-28871. `not_covered`: "Any check_option case other than 62, a core or server crash, a case 62 run whose unload or DDL did not end with rc 0, or a test that stops with a timeout before case 62."

## Actions

1. `cbrd_24751.sh` 판정 5를 triage하고 이슈 등록 여부를 정한다.
2. 위 `cubrid-tcr` 규칙 제안을 승인할지 정한다.
3. 검증된 증거가 필요하면 `cubrid-ci` 의 `collect.log` 불일치를 먼저 해결하고 같은 head를 다시 수집한다.

## Evidence files

- head 관측: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-9437/111f5321f8e1a44339b33e8c593ccb19d4fff4df/observations/20261223T064840.655409234Z-2707778-0/result.json`
- 원본 JUnit(`runs/51258864433/shell/shard/<nn>/test-results/linux_shell_64bit_optdebug.xml`) SHA-256: shard 02 `436515d98b63ec746266dabcbd05d3ffdf9927af37f9a2b4815cfe315a049768`, shard 05 `fc33c7ddd76fb286d3ee10ccd3fc0286121e245344150bbc462c19b81de16a25`
- Chronicle 실행 414425의 같은 파일 SHA-256: `bc2d5d97b7fd9c28a29e1c83022baa903afbdfd9a0af26d3413903ac471aa61a`
