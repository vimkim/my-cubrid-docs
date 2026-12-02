# CBRD-28296 CI 분석: PR #8896 run 46891636351 (`test_shell` 실패)

> **경고 보고서 (warning mode).** `report_mode.py` 판정은 `warning`입니다 (`test_sql` 증거 수집 실패, merge-base 기준선 없음). 이 스냅샷만으로 회귀(regression) 또는 근본 원인 결론을 내릴 수 없습니다. 아래 내용은 검증된 `test_shell` 요약, Chronicle 이력, 관련 PR 상태에서 관찰한 사실과 그에 따른 추론을 구분해 적습니다.

## 결론

- **판정: `blocked_on_develop_tc`.** `test_shell`의 실패 2건(`cbrd_28270`, `cbrd_27139`)은 이 PR의 TC 변경(`bug_bts_13242`)과 관계가 없습니다. 같은 실패가 같은 시간대에 무관한 PR 여러 개에서 관찰됩니다.
- 이 PR이 바꾼 `shell/_06_issues/_14_1h/bug_bts_13242/cases/bug_bts_13242.sh`는 이 run에서 **PASS**(24.259 s, shard 40, `tc/pr-8896@b6569e169b`)입니다.
- `develop` 동기화로 해결되지 않습니다: PR base `fc874e82ad` 이후 `develop`에는 무관한 엔진 커밋 1개(`09a34bf50c`, loaddb)만 있고, 비공개 TC `develop`은 `0c6a7c045` 이후 변화가 없습니다.
- **조치: rerun 하지 않습니다.** 두 TC가 `develop`에서 수정(또는 unstable 이동)된 뒤 `/run rerun 46891636351`로 `test_shell`만 다시 확인합니다.

## CI 스냅샷

| 컨텍스트 | 상태 (head `8fbb3ce3c5`) | 수집 증거 |
|---|---|---|
| `gha-ci: build (debug)` | SUCCESS | - |
| `gha-ci: build (release)` | SUCCESS | - |
| `gha-ci: test_medium` | SUCCESS | validated |
| `gha-ci: test_sql` | SUCCESS | **absent** (수집기 무결성 불일치, 아래 참조) |
| `gha-ci: test_shell` | **FAILURE** | validated: tests 3767, passed 3735, failures 2, errors 0, skipped 30 |
| `gha-ci: test_sql_by_cci` | SUCCESS | validated |

- Run: https://github.com/CUBRID/cubrid/actions/runs/46891636351 (attempt 1, `/run all`, trigger 2026-12-02T13:27:13Z)
- TC Merge Gate는 TC PR이 열려 있어 blocked 상태이며, 이는 CI-carrier 절차상 예상된 상태입니다(회귀 결과와 별개).

## 증거 범위

- PR: CUBRID/cubrid#8896, head `8fbb3ce3c57b952809de61fbd04defa76b0fe7d1` (빈 커밋, parent = merge base `fc874e82ad819596628c9503d260dfd7b7b0756a`)
- Shell 테스트케이스: `CUBRID/cubrid-testcases-private-ex` `tc/pr-8896@b6569e169bb6f86ff8822cc82d4c5c7aabb5e3fd` (shard provenance로 확인)
- 수집: `cubrid-ci 0.2.0 (fd05d75dc8ab)`, collect 시작 2026-12-02T17:04:16Z, collect exit 4, verify exit 3
- Assessment: identity `established`, observation `incomplete`, manifest `validated`, requested_summaries `partial`
- `test_sql` 수집 이슈 (kind `integrity`): `shard 01 JUnit omits 19 testcases that summary_info reports (summary_info 3562/0/0, JUnit 3543/0/0)`, 누락 케이스는 `sql/_05_plcsql/_01_testspec/_05_bug_fix/` 아래입니다. CI 판정은 SUCCESS이고 실패 케이스 0이지만, 이 보고서는 `test_sql` 증거를 검증된 것으로 다루지 않습니다.
- 증거 디렉터리(로컬): `cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8896/8fbb3ce3c5…/` observation `20261202T170418.850537406Z-534194-0`

## 실패 목록 (`test_shell`, validated)

| testcase | shard | 관찰된 signature | 기준선 분류 | PR 관련 | 신뢰도 |
|---|---|---|---|---|---|
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | 15 | `cbrd_28270-10 : NOK S2: in none of 5 rounds did the busy sessions attach uneven` (1~9 OK) | uncomparable (기준선 없음) | unlikely | high |
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | 41 | `cbrd_27139-1..22 : NOK ... no CASE/PROBE line in the gdb output` (`Function "qo_plan_cmp" not defined`, `PROBE ERROR Couldn't write extended state status: Bad address`, case 11에서 gdb 호출 중 SIGSEGV) | uncomparable (기준선 없음) | unlikely | high |

Head 실패 2, shared 0, additional 0, uncomparable 2, base-only 해당 없음.

## 원인 그룹

### A. `cbrd_28270` (CBRD-28270 연결 배치 TC)

- 관찰: TC는 2026-12-02 `develop`에 추가됨(`0c6a7c045`, #5150), 엔진 변경은 `fc874e82ad`(#8740)이며 이 PR의 base에 포함됩니다. Chronicle 이력에서 2026-12-01 이후 FAIL 7, PASS 1이며, 유일한 PASS는 엔진 PR #8740 자체 run(46579405633)입니다. 같은 signature 위치(shard 15)로 PR #8895, #8868, #8754, #8838, #8848에서도 실패합니다.
- 추론: `develop`에 들어간 TC/엔진 조합이 CI 환경에서 S2(불균등 attach) 단계를 재현하지 못합니다. 이 PR은 엔진·해당 TC를 바꾸지 않으므로 원인이 아닙니다.
- 미확인: S2 실패가 TC 타이밍 문제인지 엔진 동작 문제인지. 열린 수정 PR이나 `cubrid-tcr` blocker를 찾지 못했습니다.
- 반증 조건: 같은 `develop` 엔진/TC로 무관한 PR에서 `cbrd_28270`이 연속 PASS하면 이 분류를 다시 봅니다.
- 다음 조치: CBRD-28270 담당자에게 develop 공통 실패를 알리고 TC 수정 또는 unstable 이동을 확인합니다(이 PR 범위 밖).

### B. `cbrd_27139` (CBRD-27139 `qo_plan_cmp` gdb TC)

- 관찰: TC는 2026-12-02 `develop`에 추가됨(`3850df5d3`, #5205). 2026-12-01 이후 Chronicle 이력 FAIL 58, PASS 0. CI pod의 gdb가 csql 프로세스 함수를 호출하지 못합니다(`Couldn't write extended state status: Bad address`). 수정 PR CUBRID/cubrid-testcases-private-ex#5363 "[CBRD-27139] Move cbrd_27139 to _25_unstable: gdb in the CI pod cannot call a function of csql"가 OPEN 상태입니다(2026-12-02T12:45Z 생성).
- 추론: CI 환경(gdb/ptrace) 제약 때문에 모든 PR에서 실패합니다. 이 PR과 무관합니다.
- 반증 조건: #5363 머지 전에 무관한 PR에서 PASS가 관찰되면 재검토합니다.
- 다음 조치: private-ex#5363 머지 대기.

## 기준선 비교

- `cubrid-ci collect-base` exit 3, baseline `unavailable`: target `develop@fc874e82ad`, merge base `fc874e82ad`, observed 2026-12-02T17:06:22Z. 4개 suite 모두 기준선 summary `absent`(develop 커밋 CI 증거 없음). 정확한 merge-base 비교는 할 수 없습니다.

## 테스트케이스 이력 (`cubrid-tcc 0.3.0`)

- `cubrid-tcc sync-data --run 46891636351 --suite test_shell --revisit-limit 0` 성공. 쿼리: `cubrid-tcc history <case> --suite test_shell --json`.
- `cbrd_28270`: `SEEN_BEFORE`. 최근 FAIL run: 46882227666(#8895), 46883533814(#8868), 46886614642(#8754), 46888788379(#8838), 46891636351(#8896, 이 run, engine `8fbb3ce3c5`, shard 15), 46894093266(#8848). PASS: 46579405633(#8740, engine `b5f1651176`, tc `61fda58b8a`).
- `cbrd_27139`: `SEEN_BEFORE`. 2026-12-01 이후 FAIL 58 / PASS 0, 예: 46867882327(#8888), 46868000575(#8892), 46870861649(#8549), 46879264308(#8889), 46913895385(#8815), 46891636351(#8896, shard 41), 46894093266(#8848).
- 한계: signature 동일성은 이 run의 message와 history 패턴으로만 확인했고, 다른 실행의 retained bytes(`cubrid-tcc evidence`)는 비교하지 않았습니다. 재발은 동일 원인을 증명하지 않습니다.

## `cubrid-tcr` 기록

- `cubrid-tcr check --ci-attempt <test_shell dir>` 및 `cubrid-tcr unblock --pr 8896`: 두 실패 모두 `UNCLASSIFIED`, 적용되는 known rule 없음.
- 이번 세션에서는 `cubrid-tcr` 쓰기(signature/link/note/rule)를 **하지 않았습니다**. 사용자 지시(무관한 JIRA 이슈/tcr 규칙 자동 등록 금지)에 따라 아래는 제안만 합니다:
  - `cbrd_27139`: `link --issue CBRD-27139 --relation suspected`, note로 private-ex#5363 참조.
  - `cbrd_28270`: develop 공통 실패 signature(`cbrd_28270-10 : NOK S2`) 추가와 CBRD-28270 link.
  - 두 TC 모두 develop 공통 실패이므로 known-issue rule 제안 가능(사용자 승인 필요).
- `cubrid-jira-dup` 중복 검색은 생략했습니다: 두 실패 모두 TC를 추가한 이슈(CBRD-27139, CBRD-28270)가 이미 식별되어 있습니다.

## 우선순위 조치

1. rerun 하지 않음. 상태 `blocked_on_develop_tc`.
2. private-ex#5363(cbrd_27139) 머지와 cbrd_28270 수정이 `develop`에 반영되면 `tc/pr-8896`을 `develop` 기준으로 확인(`cubrid-pr-tc-base-check --pr 8896`) 후 `/run rerun 46891636351`로 `test_shell`만 재확인합니다.
3. `test_sql` 수집기 무결성 불일치(PL/CSQL 19 케이스 JUnit 누락)는 `cubrid-ci` 쪽 후속 확인 대상입니다. CI 판정 자체는 SUCCESS입니다.
