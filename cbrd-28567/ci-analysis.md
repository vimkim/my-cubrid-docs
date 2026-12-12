# PR #8899 CI 분석 (gha-ci run 46976359554, attempt 1)

## 요약

> 최신 관측(2026-12-12): head `d2680dc7b3`, run 48304880673. 실패는 모두 이 PR과 무관하다고 판단한다. 문서 끝의 "develop 동기화 뒤 전체 실행" 절을 본다. 아래 요약은 첫 실행(head `5928035e35`)의 것이다.

- 분석 대상: [PR #8899](https://github.com/CUBRID/cubrid/pull/8899) (CBRD-28567), head `5928035e3591156c4c0b6d05fd054714386086ae`.
- 결과:
  - test_sql 실패 1건과 test_sql_by_cci 실패 1건은 같은 testcase `cbrd_27993.sql`이고, 이 PR이 직접 원인이다.
  - 이 PR 때문에 PL/CSQL 함수의 컴파일 코드 행(`_db_stored_procedure_code`)이 OOS로 간다. 그래서 `show trace`의 `t_fn_in` SCAN 줄에 `(oos time: ...)`가 새로 붙는다.
  - 결과값 오류나 crash는 없다. trace 출력 형식만 바뀌었다.
- test_shell 실패 6건:
  - cbrd_27139와 cbrd_28270은 merge-base에서도 실패한다(develop 공통).
  - 기준선에 없는 4건 중 2건은 이 PR이 원인이다(`cbrd_25619`, `cbrd_28063`).
  - 1건(`cbrd_26403`)은 develop TC 수정(#5318)이 아직 `tc/pr-8899`에 반영되지 않아 실패했다.
  - 1건(`cbrd_20683`)은 원인을 확정하지 못했다.
- 다음 할 일: TC 기대값을 갱신할지, 엔진의 trace 집계를 고칠지 정해야 한다(아래 "권장 조치").

### 한계

- test_sql 요약은 수집기 무결성 검사에서 실패해 `collection_failed`이다.
  - 원인: shard 01의 JUnit에 PL/CSQL testcase 19개가 빠져 있다. summary_info에는 이 shard가 0 fail로 되어 있다.
  - test_sql 판정은 raw `collect/failed.list`(shard 03 `cbrd_27993.sql` 1건)와 shard 03 JUnit에서 읽었다. 검증된 요약이 아니라 raw 증거다.
- merge-base 기준선은 `partial_exact`다. test_sql 기준선도 collection_failed(immutable evidence 충돌)라서 raw verdict `pass`만 참고했다.

## CI 스냅샷

| Suite | 상태 | 판정 | 계수 (검증 여부) |
|---|---|---|---|
| build (release/debug) | SUCCESS | - | - |
| test_medium | completed, validated | PASS | 975/975 |
| test_sql | collection_failed (JUnit 누락 무결성) | FAIL | raw: shard 03 2983 중 fail 1 |
| test_sql_by_cci | completed, validated | FAIL | 18009 중 failure 1 |
| test_shell | completed, validated | FAIL | 3767 중 passed 3731, failure 6, skipped 30 |

- Run: https://github.com/CUBRID/cubrid/actions/runs/46976359554 (attempt 1)
- 수집기: `cubrid-ci 0.2.0 (fd05d75dc8ab)`, 관측 `20261203T041747Z`.
- testcase 리비전:
  - cubrid-testcases `a063a482eb`
  - cubrid-testcases-private-ex `b71c248b71`
- `github-actions: Check TC PRs` FAILURE: 이 PR에 연결된 TC PR이 없어서 생긴 것이다. 회귀와는 관계없다.

## 실패 목록과 기준선 비교

기준선은 merge-base `fc874e82ad`의 run 46915165735이다(target develop `09a34bf50c`).

| Suite | Testcase | 증상 | 기준선 | PR 관계 | 확신도 |
|---|---|---|---|---|---|
| test_sql, test_sql_by_cci | `sql/_13_issues/_26_2h/cases/cbrd_27993.sql` | Case 7의 `show trace` 2곳에서 `SCAN (table: dba.t_fn_in)` 줄 끝에 `(oos time: ?, fetch: ?, ioread: ?)`가 추가됨 | additional_on_head (기준선 sql_by_cci 0 fail, sql raw pass) | direct | 높음 |
| test_shell | `shell/_10_plcsql/cbrd_25619/cases/cbrd_25619.sh` | test6, test7에서만 `FUNC` fetch +7 (142 vs 135, 157 vs 150). SCAN fetch는 기대값과 같음 | additional_on_head | direct | 중상 |
| test_shell | `shell/_06_issues/_26_2h/cbrd_28063/cases/cbrd_28063.sh` | S5-rc, S5-rr: "held once" 검사에서 `yes 2` (기대 `yes 1`). S5의 나머지 결과 검사는 모두 OK | additional_on_head | direct | 중상 |
| test_shell | `shell/_40_guava/cbrd_26403/cases/cbrd_26403.sh` | `[NOK] s_iscan : cost=1006/1007` | additional_on_head | unlikely | 높음 |
| test_shell | `shell/_06_issues/_16_2h/cbrd_20683/cases/cbrd_20683.sh` | 4K DB의 `spacedb` 출력에서 volume 0과 합계의 used 열이 다름 (60열에서 잘려 수치는 보이지 않음) | additional_on_head | unknown | 낮음 |
| test_shell | `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | develop 공통 실패 | also_observed_on_base | unlikely | 높음 |
| test_shell | `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | develop 공통 실패 | also_observed_on_base | unlikely | 높음 |

계수: head 실패 8건(sql 1, sql_by_cci 1, shell 6), 기준선과 공통 2건, head에만 있는 것 6건, base에만 있는 것 0건.

## 원인 분석

### A. 시스템 클래스의 큰 행이 OOS로 감: trace와 fetch 수 변화 (cbrd_27993, cbrd_25619)

**관측**

- develop에서는 시스템 클래스가 OOS 대상에서 모두 빠진다. `locator_finalize_oos_record`와 `heap_attrinfo_transform_to_disk_internal`에 `!oid_is_system_class` 조건이 있다.
- 이 PR(ae36fb4cab)은 그 조건을 `!oid_is_oos_excluded_class`(root class와 `_db_serial`만 제외)로 바꾼다. 그래서 시스템 클래스 행도 `heap_oos_inline_target_size()`의 자동 기준을 넘으면 OOS로 간다. 이 기준은 16K 페이지에서 약 4KB이다.
- PR 빌드(ae36fb4, debug)의 SA 모드에서 TC의 함수 두 개를 만들고 `_db_stored_procedure_code`를 조회했다:
  - `f_det` (`return x`): `char_length(ocode)` = 2400
  - `f_nondet` (`s_calls.next_value` 사용): `char_length(ocode)` = 4520
- CI에서 실패한 trace는 `f_nondet` 질의와 NOT DETERMINISTIC으로 다시 선언한 `f_det`(serial 사용) 질의 두 개다. `f_det`(deterministic) 질의의 trace는 기대값과 같다.
- `scan_manager.c`는 scan이 진행되는 동안 스레드의 `oos_read_stats` 증가분을 그 scan의 `scan_stats.oos_reads`에 더한다. fetch가 1 이상이면 `(oos time: ...)`를 출력한다.

**추론**

- 함수 조건 `c.k = f_xxx (t.a)`는 `t_fn_in` scan 안에서 평가된다. 이때 PL 서버가 함수 코드를 읽어 오면서 생긴 OOS 읽기가 그 scan의 통계에 잡힌다.
- 코드 행이 기준(약 4KB)을 넘는 함수만 OOS로 가므로 실패 패턴(3개 중 2개)과 맞는다.
- cbrd_25619의 test6/test7은 `@collect_exec_stats = 1`로 다른 서버 스레드의 fetch까지 센다. 여기서 PL/CSQL 함수 `my_len_sql`(SELECT 포함)의 FUNC fetch가 7 늘어난 것도 같은 원인으로 본다.
- cbrd_25619의 이전 flaky 실패(PR #8889 등)는 모든 test에서 SCAN fetch가 8 대 4로 달랐다. 이번 증상은 그것과 다르다.

**미확인**

- `my_len_sql`의 코드 행 크기는 직접 재지 않았다.
- trace에 OOS가 표시된 것이 코드 행 로드 때문인지는 CS 모드 trace로 직접 확인하지 않았다. 로컬 포트 1523을 다른 worktree가 쓰고 있어 CS 서버를 띄우지 않았다.

**반증 조건**

- PR 빌드 CS 모드에서 `f_nondet` 질의의 trace에 `oos`가 없으면 이 추론은 틀리다.
- `ocode`를 4KB 미만으로 줄인 함수에서도 `oos`가 나오면 이 추론은 틀리다.

### B. `_db_histogram`의 REC_BIGONE 행이 OOS로 바뀜: fault injection hold 횟수 (cbrd_28063 S5)

**관측**

- S5는 "1000 bucket, 긴 문자열로 histogram 행을 한 페이지보다 크게(overflow record) 만든 S1"이다.
- 이 PR에서는 그 행이 REC_BIGONE 대신 OOS 열을 가진 행이 된다.
- S5-rc와 S5-rr 모두:
  - R이 읽은 histogram(0.1), 재컴파일 결과(0.1), 새 세션 결과는 OK다.
  - hold 횟수만 2회다.
- hold는 `heap_file.c`에서 non-transaction snapshot의 version walk가 첫 버전을 볼 때 한 번 찍힌다(`FI_TEST_HEAP_PREV_VERSION_WALK_HOLD`).

**추론**

- OOS 행을 읽는 경로가 같은 행의 version walk를 두 번 한다. 후보는 두 가지다:
  - 버퍼 크기가 모자라 바깥에서 다시 읽는다.
  - OOS 값을 펼치는 과정에서 다시 읽는다.
- 읽기 결과가 맞으므로 지금 증거로는 정합성 결함이 아니다. 하지만 두 번째 walk가 W의 커밋 뒤에 일어나므로 원인 확인이 필요하다.

**미확인**

- 두 번째 hold를 찍은 호출 경로.

**반증 조건**

- develop 빌드에서 `_db_histogram` 행을 OOS로 강제했는데도 hold가 1회면, 2회 hold는 이 PR의 OOS 준비 경로에서 생긴 것이다.

### C. 이 PR과 관계없음

- **cbrd_26403:** 같은 서명(`cost=1006/1007`)이 PR #8886, #8889, #8878과 develop에서 반복된다(이전 실패 46회). develop TC에서 `[CBRD-28419] ... so the s_iscan cost does not depend on vacuum` (private-ex #5318, `45f876e85`)으로 고쳐졌지만 `tc/pr-8899`에는 없다.
- **cbrd_28270:** merge-base와 다른 PR에서도 실패하는 develop 공통 실패다(32 fail / 9 pass). 규칙은 없다.
- **cbrd_27139:** merge-base에서도 실패한다. private-ex #5363(`cf01da9b0`)으로 `_25_unstable`로 옮겨졌지만 `tc/pr-8899`에는 없다.
- **`tc/pr-8899`:** private-ex `origin/develop`보다 6커밋 뒤에 있다.

### D. 미확정: cbrd_20683

**관측**

- 4K 페이지 DB의 `spacedb` 출력에서 volume 0의 used 열이 다르다.
- 같은 모양의 실패가 다른 PR에서 15회 있었다(#8504, #8759 등).

**추론**

- 4K에서는 OOS 자동 기준이 약 1KB이다. 이 PR에서는 생성 시 카탈로그 행 일부가 OOS 파일로 가서 volume 0 사용량이 바뀔 수 있다. 다만 과거 flaky 실패와 출력 모양이 같아서 구분할 수 없다.

**다음 확인**

- PR 빌드와 develop 빌드에서 이 TC를 로컬로 각각 돌려 `volume.log`의 수치를 비교한다.

## 권장 조치 (우선순위 순)

1. **A를 어떻게 처리할지 결정한다.** 아래 둘 중 하나를 고른다.
   - (a) 기대값 갱신: `tc/pr-8899`에서 `cbrd_27993.answer`와 `cbrd_25619` `test6/test7.answer_debug`(release `.answer`도 확인)를 갱신한다.
     - trace는 페이지 크기와 코드 크기에 따라 달라지므로 TC 작성자(CBRD-27993, CBRD-26793)와 합의가 필요하다.
   - (b) 엔진 수정: PL 콜백이 카탈로그를 읽어 생긴 OOS 읽기가 바깥 scan 통계에 잡히지 않게 한다.
     - 이 PR의 범위를 넘으므로 후속 이슈로 빼는 편이 낫다.
   - 권장: (a). heap fetch도 이미 같은 방식으로 바깥 scan에 섞여 집계되고(`?`로 가려짐), OOS 줄만 마스킹되지 않아 드러났기 때문이다.
2. **cbrd_28063 S5의 2회 hold 원인을 추적한다.** PR 빌드 debug에서 S5만 돌리고 hold 시점의 스택을 확인한다. 정합성 문제가 아니면 TC 기대값을 바꿀지 판단한다(S5의 전제인 "overflow record"가 이 PR로 사라지므로 TC 설명도 갱신 대상이다).
3. **cbrd_20683을 로컬에서 비교 실행해** PR 관계를 확정한다.
4. **CI 재실행 전에 `tc/pr-8899`에 develop을 반영한다.** 이렇게 하면 cbrd_26403(#5318)과 cbrd_27139(#5363)의 실패가 사라진다. 엔진 head를 develop으로 rebase할지는 #8845 머지 여부와 함께 정한다.
5. 위를 반영한 뒤 `/run rerun 46976359554` 또는 `/run all`을 돌린다. TC 변경이 `cases/`와 `answers/` 밖에도 있으면 rerun을 쓸 수 없다. 실행은 별도 승인을 받는다.

## cubrid-tcr 기록

- note: `cbrd_27993.sql`, `cbrd_25619.sh`, `cbrd_28063.sh` (PR #8899 원인 설명)
- signature: `cbrd_26403.sh` `cbrd26403-s-iscan-cost-1006`
- link: `cbrd_26403.sh` → CBRD-28419 (tracks)
- 제안(승인 필요): `cbrd_28270.sh` develop 공통 실패에 known rule 추가

## 증거 파일

- head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8899/5928035e3591156c4c0b6d05fd054714386086ae/`
- baseline bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/fc874e82ad819596628c9503d260dfd7b7b0756a/`
- test_sql raw: `.../runs/46976359554/attempts/1/test_sql/raw/collect/failed.list`, `raw/shards/03/linux_sql_64bit_optdebug.xml`
- 이력: cubrid-tcc 동기화 2026-12-03T04:23Z, 이전 실패 run 46879264308(#8889 cbrd_25619), 47011436532 및 46935939492(cbrd_26403), 45934141047(cbrd_20683)

## 로컬 확인 결과 (2026-12-03, 후속)

사용자 승인(2026-12-03)에 따라 원인과 수치를 로컬에서 확정했다. 원격 push, 외부 메시지, CI 재실행은 하지 않았다.

### 실행 환경

- 실행 방식: native cubrid-testkit 포커스 실행이고, 격리(containment)를 켜고 attempt마다 설치본을 복사해 썼다.
- PR 빌드: `5928035e35` (debug)
- 베이스 빌드: `57c6925c23` (debug)
  - #8845 head이고 이 PR의 부모 커밋이다.
- testcase:
  - private-ex `b71c248b71`
  - cubrid-testcases `a063a482eb`
  - 둘 다 CI와 같은 리비전이다.
- 첫 `cbrd_28063` 실행은 두 빌드 모두 JDBC jar가 없어 S3 준비 단계에서 중단됐다(무효). 그래서 `cubrid-jdbc` 서브모듈을 넣어 다시 설치한 뒤 r2로 다시 돌렸다.

| Testcase | 베이스 57c6925 | PR 5928035 | 결론 |
|---|---|---|---|
| `cbrd_20683` | PASS (verify 통과) | 2번 NOK, CI와 같음 | **PR 원인 확정**(결정적 재현) |
| `cbrd_25619` | PASS (verify 통과) | 6, 7번 NOK: FUNC 142/135, 157/150 | **PR 원인 확정**, CI와 같은 수치 |
| `cbrd_28063` (r2) | PASS (S5 hold `yes 1`) | S5-rc, S5-rr NOK `yes 2`, 나머지 OK | **PR 원인 확정** |
| `cbrd_27993.sql` | (CI merge-base PASS) | FAIL, 차이 2줄 | **PR 원인 확정** |

### 수치

- **`cbrd_20683` (4K 페이지 DB):** `spacedb` 결과에서 used 크기가 아래처럼 늘었다.

  | 항목 | 기대값 | PR 빌드 |
  |---|---|---|
  | volume 0 | 18.8M | 19.0M |
  | PERMANENT DATA | 20.5M | 20.8M |
  | 합계 | 21.0M | 21.2M |

  - 이유: 카탈로그 행 가운데 4K 페이지의 OOS 기준(약 1KB)을 넘는 것이 OOS 페이지로 가기 때문이다.
  - CI 이력에 있던 다른 PR의 같은 모양 실패(15회)는 이번 결정적 실패와 원인이 다르다.
- **PL/CSQL 함수 코드 행 크기:** PR 빌드에서 `_db_stored_procedure_code.ocode`를 쟀다. 16K 페이지 기준은 약 4KB이다.

  | 함수 | `ocode` 길이 | 저장 위치 |
  |---|---|---|
  | `my_len_sql` (`cbrd_25619`) | 5152 | OOS |
  | `f_nondet` (`cbrd_27993`) | 4520 | OOS |
  | `f_det` (DETERMINISTIC) | 2400 | inline |

### `cbrd_28063` S5: hold가 2회인 이유 (코드 경로)

- **베이스(REC_BIGONE):**
  1. 클라이언트 fetch(`locator_return_object` → `locator_get_object(COPY)`)는 copy area로 행을 읽는다.
  2. version walk 안에서 큰 undo 레코드가 copy area에 들어가지 않으면, fault injection 지점보다 먼저 `S_DOESNT_FIT`으로 나온다(`heap_file.c`, walk loop의 `goto end`).
  3. copy area를 키운 재시도에서만 walk가 성공하므로 hold는 1회다.
- **PR(OOS):**
  1. walk가 읽는 것은 작은 stub 행이라 copy area에 들어간다. 그래서 hold(fault injection 900000)가 먼저 찍힌다.
  2. 그 다음 OOS 값을 펼치는 `heap_oos_build_record`에서 copy area가 모자라 `S_DOESNT_FIT`이 된다. 이는 `locator_return_object`의 주석이 말하는 grow-and-retry 프로토콜이다.
  3. 재시도에서 walk가 한 번 더 일어나 hold가 2회가 된다.
- **정합성:** 읽은 histogram(0.1, 0.1)과 새 세션 결과(0.00111111)는 베이스와 같다.
- **미확인:** 두 번째 hold의 호출 스택은 gdb로 직접 찍지 않았다. TC 정리 단계에서 서버 로그가 지워져 hold 로그의 LSA도 남지 않았다.
- **TC 처리 후보:** S5의 전제("histogram 행이 한 페이지보다 큰 overflow record")가 이 PR로 사라진다. 그래서 S5의 기대값을 `yes 1 | yes 2`로 넓히거나, S5의 검사 의도를 다시 정해야 한다. TC 작성자와 합의가 필요하므로 초안을 만들지 않았다.

### 기대값 갱신 초안 (로컬 브랜치, push 안 함)

- **cubrid-testcases** `CBRD-28567-pr8899-answers`: `origin/tc/pr-8899` 기준이다.
  - `f219a4d0a Revise testcase for cbrd_27993: ...`
  - Case 7의 trace 2줄(367, 412)에 `(oos time: ?, fetch: ?, ioread: ?)`를 추가했다.
  - test_sql과 test_sql_by_cci가 같은 `.answer`를 쓴다.
- **cubrid-testcases-private-ex** `CBRD-28567-pr8899-answers`: `origin/tc/pr-8899` 기준이다.
  - `05bf92ceb Revise testcase for cbrd_20683: ...`: `volume.answer` 3줄
  - `dbd897288 Revise testcase for cbrd_25619: ...`: `test6/test7.answer_debug` 각 2줄
- **검증:** 초안 TC로 PR 빌드에서 세 건 모두 PASS했다(`testkit-focused.py verify` 통과).
  - attempt: `~/tk/pr8899-draft-27993`, `~/tk/pr8899-draft-20683`, `~/tk/pr8899-draft-25619`
  - 메시지만 고친 amend 전 커밋에서 실행했고, tree는 위 커밋과 같다(sql `5e0a2133`, private-ex `7fc4c7e4`).
- `cubrid-tc-rules-check`(SQL)는 PASS했다. 처음 커밋 제목은 경고를 받았고, 지금의 `Revise testcase for` 형식으로 고쳤다.
- **측정하지 않은 것:**
  - `cbrd_25619`의 release `.answer`: CI는 debug만 돌리지만 QA의 release 실행에서 값이 바뀔 수 있다.
  - `cbrd_20683`의 `volume_win.answer` (Windows)

### cubrid-tcr

- 규칙 `cbrd-28580-cbrd28270-s2-never-uneven`을 등록했다(사용자 승인).
  - signature: `cbrd28270-s2-precondition-never-uneven`
  - issue: CBRD-28580
- 이번 run에 `--record`로 다시 검사해 `cbrd_28270`이 `known`으로 바뀐 것을 확인했다.

## 기대값 반영과 CI 재실행 (2026-12-04, 사용자 승인)

- **`cbrd_28063` S5 수정:** private-ex `74b7ede12`. S5만 fault injection 900000 hold를 1회 또는 2회 허용하고, S5 설명을 OOS 전제로 고쳤습니다. S1, S7은 1회만 허용합니다.
  - PR 빌드 `5928035`: PASS, S5-rc/rr `yes 2` (`~/tk/pr8899-draft-28063`)
  - 베이스 빌드 `57c6925`: PASS, S5-rc/rr `yes 1` (`~/tk/pr8899-draft-base-28063`)
- **push (fast-forward):**
  - cubrid-testcases `tc/pr-8899`: `a063a482e..f219a4d0a`
  - private-ex `tc/pr-8899`: `b71c248b7..74b7ede12` (`05bf92ceb`, `dbd897288`, `74b7ede12`)
  - `cubrid-tc-rules-check --pr 8899`: PASS (SQL TC 파일 변경 없음, answer만 변경)
- **TC PR:** 변경 설명 코멘트를 남기고 `hornetmj`에게 리뷰를 요청했습니다. 둘 다 이전 요청이나 리뷰는 없었습니다.
  - [cubrid-testcases#4654](https://github.com/CUBRID/cubrid-testcases/pull/4654#issuecomment-7410242653)
  - [private-ex#5368](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5368#issuecomment-7410243451). S5 방향에 대한 TC 작성자(CUBRID/cubrid#8624) 확인 요청을 포함합니다.
- **CI:** [`/run rerun 46976359554`](https://github.com/CUBRID/cubrid/pull/8899#issuecomment-7410278378)를 2026-12-04T11:34:32Z에 게시했고, run [47326456991](https://github.com/CUBRID/cubrid/actions/runs/47326456991)이 받았습니다. `cubrid-ci-watch` 요청은 #193입니다.
  - `cubrid-pr-tc-base-check`: 두 저장소 모두 stale (develop보다 39커밋 뒤). 사용자가 알고 승인했습니다.
  - develop 반영은 하지 않았으므로 엔진 head parity 문제는 없습니다. `sql/_13_issues`(2009건)는 light shard 1개, 120분 안에 들어갑니다.
- **예상 잔여 실패:** `cbrd_26403`(#5318)와 `cbrd_27139`(#5363)의 TC 수정은 develop에만 있습니다. #8845가 머지된 뒤 엔진을 develop으로 rebase하고 `tc/pr-8899`를 동기화하면 해소됩니다. `cbrd_28270`은 `cubrid-tcr` 규칙으로 known 처리됩니다(develop 수정: #5383).

## 재실행 결과: run 47326456991 (CI watch #193, 2026-12-04)

### 요약

- 대상: head `5928035e3591156c4c0b6d05fd054714386086ae` (엔진 변경 없음), `/run rerun 46976359554`로 시작한 [run 47326456991](https://github.com/CUBRID/cubrid/actions/runs/47326456991) attempt 1.
- **수정한 TC 4건은 모두 PASS다.** `cbrd_27993`(test_sql, test_sql_by_cci), `cbrd_25619`, `cbrd_20683`, `cbrd_28063`(test_shell).
- **test_shell의 실패는 `cbrd_27139` 1건뿐이다.** 실패 모양은 원래 run과 merge-base run에서 본 gdb 서명과 같다. 이 PR이 새로 만든 실패는 관측되지 않았다.
- 예상한 PR 무관 실패 3건 가운데 `cbrd_26403`과 `cbrd_28270`은 이번에 PASS했다. 두 TC의 수정은 `tc/pr-8899`에 아직 없으므로, 고쳐졌다는 뜻이 아니라 이번 실행에서 실패가 나오지 않았다는 뜻이다.
- 다음 할 일: #8845 머지 뒤 엔진 rebase와 `tc/pr-8899` develop 동기화를 하면 `cbrd_27139`(develop에서 `_25_unstable`로 이동, private-ex #5363)는 CI 대상에서 빠진다. 그 전에 merge를 진행하려면 `/cubrid-pr-merge 8899`의 force-merge 경로로 판단한다.

### 한계 (보고 모드: warning)

- `report_mode.py` 결과는 `warning`이다(`observation: incomplete`, `requested_summaries: partial`, baseline `partial_exact`). 회귀나 근본 원인에 대한 새 결론은 이 스냅샷으로 내리지 않는다.
- 원인: test_sql 요약이 `collection_failed`이다. 이번 run의 문제가 아니라, rerun source run 46976359554의 `test_sql/raw/github/collect.log`가 이미 보관된 immutable 증거와 내용이 달라 수집기 무결성 검사에서 막혔다. 이전 분석(첫 절)의 test_sql collection_failed와 같은 source다. merge-base test_sql도 같은 상태다.
- test_sql 판정은 검증된 요약이 아니라 raw 증거(GitHub job 로그)에서 읽었다.
- test_shell, test_sql_by_cci는 `rerun.mode = partial`이다. 이번 계수는 재실행에서 고른 case만 센다. 나머지 case의 판정은 source run 46976359554의 것이다.
- test_medium은 `carried_forward`다. 이번 실행은 case를 돌리지 않았고 판정은 source(975/975 PASS)를 그대로 쓴다.

### CI 스냅샷

| Suite | 상태 | 판정 | 이번 실행 계수 | 근거 |
|---|---|---|---|---|
| build (debug/release) | SUCCESS | - | - | status |
| test_medium | completed, validated (carried_forward) | PASS | 0 실행 (source 975/975) | summary |
| test_sql | collection_failed (source 무결성 충돌) | SUCCESS | raw: 2009 중 OK 2009, Fail 0 | job 145019981310 로그 |
| test_sql_by_cci | completed, validated (partial) | PASS | 2009 중 passed 2009 | summary |
| test_shell | completed, validated (partial) | FAIL | 6 중 passed 5, failure 1 | summary |

- testcase 리비전:
  - cubrid-testcases `f219a4d0a52a8c6aa012e6de46379b57cf0df1de` (`tc/pr-8899`, sql·sql_by_cci)
  - cubrid-testcases-private-ex `74b7ede12f278ad94dae35d96783a71fdfc04cf9` (`tc/pr-8899`, shell)
- 빌드: run 46976359554의 빌드를 다시 썼다(`build.read`: sha `5928035e35`, shell debug `-m optdebug`, sql_by_cci release).
- rerun 계획(`split.meta`): shell `rerun_failed=6 rerun_changed=3 rerun_short=0 rerun_unrun=0`, sql·sql_by_cci `rerun_failed=1 rerun_changed=202`, `units=2009`.
- 수집기: `cubrid-ci 0.2.0 (fd05d75dc8ab, release)`, 관측 `20261204T122234.466758744Z`. collect exit 4, verify exit 3.
- `github-actions: Check TC PRs` FAILURE(run 46976116968, 2026-12-02)는 TC merge gate다. 회귀 결과와 따로 다루고, 최종 merge handoff에서 정리한다. TC PR cubrid-testcases#4654(head `f219a4d0a5`)와 private-ex#5368(head `74b7ede12f`)은 OPEN이고 아직 리뷰가 없다.

### 수정한 TC 4건: FAIL에서 PASS로

같은 엔진 `5928035e35`에서 TC 리비전만 바뀌었다(sql `a063a482eb`→`f219a4d0a`, private-ex `b71c248b71`→`74b7ede12`). 따라서 이 PASS는 기대값 갱신의 결과이고, flaky 판단 근거가 아니다.

| Suite | Testcase | source run 46976359554 | run 47326456991 | 근거 |
|---|---|---|---|---|
| test_sql | `sql/_13_issues/_26_2h/cases/cbrd_27993.sql` | FAIL | OK (`1940/2009 [OK]`) | job 로그 (raw, 미검증) |
| test_sql_by_cci | `sql/_13_issues/_26_2h/cases/cbrd_27993.sql` | FAIL | PASS (0.939s) | shard 00 JUnit, 검증된 요약 |
| test_shell | `shell/_06_issues/_16_2h/cbrd_20683/cases/cbrd_20683.sh` | FAIL | PASS (7.2s) | shard 00 JUnit, 검증된 요약 |
| test_shell | `shell/_10_plcsql/cbrd_25619/cases/cbrd_25619.sh` | FAIL | PASS (8.4s) | 위와 같음 |
| test_shell | `shell/_06_issues/_26_2h/cbrd_28063/cases/cbrd_28063.sh` | FAIL | PASS (52.4s) | 위와 같음 |

### test_shell 재실행 6건

| Testcase | 결과 | 분류 | PR 관계 |
|---|---|---|---|
| `shell/_06_issues/_26_2h/cbrd_27139/cases/cbrd_27139.sh` | FAIL (253.9s) | 기존 develop 공통 실패, merge-base에서도 실패 | unlikely |
| `shell/_40_guava/cbrd_26403/cases/cbrd_26403.sh` | PASS (8.3s) | 이번엔 실패 안 함. 수정(#5318)은 `tc/pr-8899`에 없음 | 해당 없음 |
| `shell/_40_guava/cbrd_28270/cases/cbrd_28270.sh` | PASS (462.7s) | 이번엔 실패 안 함. known rule `cbrd-28580-cbrd28270-s2-never-uneven` | 해당 없음 |
| `cbrd_20683`, `cbrd_25619`, `cbrd_28063` | PASS | 위 표 참고 | - |

계수: 실행 6, PASS 5, FAIL 1. head에 새로 생긴 실패는 0건이다.

### `cbrd_27139` 관측

- **관측:**
  - NOK 판정 22개(OK 0개)가 모두 "no CASE line in the gdb output" 또는 "no PROBE line"이다. gdb 출력에 `Function "qo_plan_cmp" not defined`와 `PROBE ERROR Couldn't write extended state status: Bad address`가 있다.
  - NOK 구성(메시지 안 NOK 문자열 88개)이 source run 46976359554와 merge-base `fc874e82ad`의 run 46915165735와 같다.
  - `cubrid-tcr check --ci-attempt ... --record`: verdict `no_match`(규칙 없음), record `unchanged`, signature `cbrd27139-gdb-qo-plan-cmp-undefined`.
  - tcr 링크: CBRD-28579 (tracks, Open, "[TC][seems-broken] cbrd_27139.sh: CI에서 gdb로 qo_plan_cmp를 호출하지 못해 모든 PR의 test_shell을 실패시킨다").
  - Chronicle 이력: failure 135, pass 0 (develop 106, unknown 29), 2026-12-02T05:05Z ~ 2026-12-04T11:51Z.
  - `cubrid-tc-health` (캐시 스냅샷): `untriaged_repeated`, `TRIAGE_AND_REGISTER`. `pr 8899` 결과에는 이 TC 하나만 있다.
- **추론:** CI 환경의 gdb 호출 문제이고 엔진 변경과는 관계없다. 확신도 높음.
- **반증 조건:** develop 동기화(`_25_unstable` 이동) 뒤에도 같은 TC나 다른 gdb 기반 TC가 이 PR에서만 실패하면 다시 본다.
- **다음 할 일:** develop 동기화로 CI 대상에서 빠진다(private-ex #5363 `cf01da9b0`).

### 기준선

- merge-base `fc874e82ad819596628c9503d260dfd7b7b0756a`, target develop `09a34bf50ca317cba348ee11144a18094b6ddddf`, run 46915165735. 재수집 결과 `partial_exact`(test_sql 기준선 collection_failed, 나머지 validated), 관측 2026-12-04T12:25:41Z.

### cubrid-tcr 기록

- 새 쓰기 없음. `check --record`는 `cbrd_27139`를 기존 signature에 `unchanged`로 기록했다.
- 제안(승인 필요, 선택): `cbrd_27139` known rule. develop 동기화로 대상에서 빠지므로 급하지 않다. CBRD-28579가 이미 추적한다.

### 증거 파일

- head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8899/5928035e3591156c4c0b6d05fd054714386086ae/providers/github-actions/runs/47326456991/attempts/1/`
  - `test_shell/summary.json`, `test_shell/raw/shards/00/linux_shell_64bit_optdebug.xml`, `test_shell/failures/shell_06_issues_26_2h_cbrd_27139_cases_cbrd_27139_sh-a09e056b7e/`
  - `test_sql_by_cci/summary.json`, `test_sql_by_cci/raw/shards/00/linux_sql_by_cci_64bit_release.xml`
  - `test_sql/raw/plan/split.meta` (요약 없음)
- observation: `.../observations/20261204T122234.466758744Z-1396804-0`
- test_sql raw 판정: GitHub job 145019981310 (`sql / shard sql 00`) 로그. 마지막 줄 `Total:2009 Success:2009 Fail:0`.
- baseline bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/fc874e82ad819596628c9503d260dfd7b7b0756a/`
- Chronicle: `cubrid-tcc sync-data --run 47326456991 --suite shell` (partial snapshot 1, unavailable file 1). `sync_hint`의 2026-11-20 ~ 11-25 구간은 동기화하지 않았다.

## develop 동기화 뒤 전체 실행: run 48304880673 (CI watch #227, 2026-12-12 분석)

### 요약

- 대상: head `d2680dc7b396df21097778de5cc1e81c038762f7`. #8845 head `093acb1549`와 develop `7cba3fe9e4`를 머지한 커밋이다. `/run all`([comment](https://github.com/CUBRID/cubrid/pull/8899#issuecomment-7551421012))로 시작한 [run 48304880673](https://github.com/CUBRID/cubrid/actions/runs/48304880673) attempt 1.
- **실패한 testcase는 모두 merge-base에서도 실패하거나, develop에서 자주 실패하는 flaky TC다. 이 PR이 원인이라는 증거는 없다.**
  - test_shell 3건: `bug_bts_14565`(crash), `cbrd_27287`, `cbrd_28403`.
  - test_sql 1건: `cbrd_28643`.
  - test_sql_by_cci 327건: merge-base와 목록이 정확히 같다.
- `bug_bts_14565`의 crash(`classobj_find_constraint_by_name`)는 CBRD-28653이다. 수정 [#9022](https://github.com/CUBRID/cubrid/pull/9022)(`1283b596bc`)는 develop에 2026-12-09T23:02Z에 들어갔다. 이 head에는 아직 없다.
- 다음 할 일: develop을 다시 동기화한다. 이때 private-ex `tc/pr-8899`의 `cbrd_20683/cases/volume.answer`가 develop(CBRD-28671)과 다시 충돌하므로 값을 다시 재야 한다.

### 한계 (보고 모드: warning)

- `report_mode.py` 결과는 `warning`이다(`observation: incomplete`, `requested_summaries: partial`, baseline `partial_exact`). 이 스냅샷만으로 회귀나 근본 원인을 확정하지 않는다. 아래의 PR 관계 판정은 검증된 suite 증거, merge-base 비교, 다른 PR의 증거, JIRA를 합친 판단이다.
- test_sql은 head와 merge-base 모두 `collection_failed`이다. 수집기 무결성 검사 결과: shard 01 JUnit에 PL/CSQL testcase 19개가 빠져 있다(summary_info 3562/0/0, JUnit 3543/0/0). 빠진 19개는 summary_info에서 모두 pass다. 같은 누락이 merge-base run 48336706054에도 있으므로, 이 PR의 문제가 아니라 CI 산출물 문제로 본다.
- test_sql 판정은 검증된 요약이 아니라 raw 증거에서 읽었다: `test_sql/raw/collect/failed.list`(shard 03 `cbrd_28643.sql` 1건)와 shard별 `summary_info`(shard 03만 fail 1, 나머지 0).
- test_sql_by_cci는 Chronicle에 suite가 없어서 testcase 이력을 조회하지 못했다.

### CI 스냅샷

| Suite | 상태 | 판정 | 계수 | 근거 |
|---|---|---|---|---|
| build (debug/release) | SUCCESS | - | - | status |
| test_medium | completed, validated | PASS | 975/975 | summary |
| test_sql | collection_failed (shard 01 JUnit 19건 누락) | FAIL | raw: fail 1 (shard 03) | `failed.list`, `summary_info` |
| test_shell | completed, validated | FAIL | 3843 중 passed 3810, failure 2, error 1, skipped 30 | summary |
| test_sql_by_cci (optional) | completed, validated | FAIL | 18036 중 passed 17709, failure 327 | summary |

- testcase 리비전: cubrid-testcases `659949064da4` (`tc/pr-8899`), cubrid-testcases-private-ex `e767146c1` (`tc/pr-8899`).
- 수집기: `cubrid-ci 0.2.0 (16d01291fab2, release)`, 관측 `20261212T083156.310750391Z`. collect exit 4, verify exit 3.
- `Check TC PRs` FAILURE는 TC merge gate다. 회귀 결과와 따로 다루고 최종 merge handoff에서 정리한다.

### 실패 목록과 기준선 비교

merge-base: develop `7cba3fe9e4513ad6c695dbe8c3ca7e950ad31e22`, [run 48336706054](https://github.com/CUBRID/cubrid/actions/runs/48336706054). 기준선은 `partial_exact`다(test_sql collection_failed, 나머지 validated).

| Suite | Testcase | 결과 | 증상 | 기준선 | 분류 | PR 관계 | 확신 |
|---|---|---|---|---|---|---|---|
| shell | `shell/_06_issues/_15_1h/bug_bts_14565/cases/bug_bts_14565.sh` | error | csql core `classobj_find_constraint_by_name` (class_object.c:3917) ← `qo_is_prefix_index`, `i__db_class_class_of` | also_observed_on_base (같은 함수의 core) | 알려진 버그, 수정이 head에 없음 (CBRD-28653) | unlikely | high |
| shell | `shell/_06_issues/_26_2h/cbrd_28403/cases/cbrd_28403.sh` | failure | `cbrd_28403-23 : NOK s2: 3 fallback runs came after the holder sent its rollback` | additional_on_head | strict flaky (CBRD-28729) | unlikely | high |
| shell | `shell/_06_issues/_26_2h/cbrd_27287/cases/cbrd_27287.sh` | failure | `cbrd_27287-10` (JDBC round 3) NOK: `TRACE NULL`, send queue full `only the callback channel may wait` | additional_on_head | strict flaky | unlikely | medium |
| sql | `sql/_13_issues/_26_2h/cases/cbrd_28643.sql` | failure | 질의 재작성 출력에 `on ? <> ?`가 남음 (optimizer) | also_observed_on_base (raw `failed.list`) | 반복 실패, TCR 미등록 | unlikely | high |
| sql_by_cci | 327건 (timezone 240, `_17_sql_extension2` 19, `_23_apricot_qa` 14 등) | failure | 예: CCI 결과의 timestamptz 밀리초 표시가 기대값과 다름 | also_observed_on_base (327/327 같은 목록) | known noisy job (`sql-by-cci-every-branch-20270108`) | unlikely | high |

계수 대조: head 실패 shell 3 + sql 1 + sql_by_cci 327 = 331. 그중 also_observed_on_base 329, additional_on_head 2(`cbrd_28403`, `cbrd_27287`), uncomparable 0. base_only: shell `check_option.sh`(failure), `cbrd_22509.sh`(error).

### 원인 분석

#### A. `bug_bts_14565`: CBRD-28653 (deadlock 희생 뒤 해제된 클래스 정보 사용)

- 관측: head core는 `classobj_find_constraint_by_name` ← `classobj_find_class_index` ← `qo_is_prefix_index` ← `qo_search_planner`이다. csql 프로세스(클라이언트)의 crash다. merge-base run 48336706054와 PR #9030 run 48048219788(head `97693b6`, #8899 커밋 없음)에서도 같은 함수의 core가 나왔다.
- 관측: CBRD-28779(같은 stack, 같은 `i__db_class_class_of`)는 CBRD-28653의 Duplicate로 Resolved다. CBRD-28653(Closed, Fixed)의 수정 #9022 `1283b596bc`는 develop에 있지만 head `d2680dc7b3`의 조상이 아니다.
- 추론: DROP TABLE이 UPDATE STATISTICS와 교착되어 희생되면 워크스페이스의 클래스 정보가 해제되고, 옵티마이저가 해제된 정보로 계획을 계속 세운다. 이 PR이 바꾸는 서버 쪽 카탈로그 행 저장 방식(OOS)과는 경로가 다르다.
- 반증 조건: develop 재동기화(`1283b596bc` 포함) 뒤에도 같은 core가 이 PR에서만 나오면 다시 분석한다.
- 다음 할 일: develop 재동기화.

#### B. `cbrd_28403`, `cbrd_27287`: develop에서 자주 실패하는 flaky TC

- 관측(cubrid-tc-health 캐시, 최근 14일): `cbrd_28403` 실패 103 / 통과 433(19.2%, 66개 PR), `cbrd_27287` 실패 66 / 통과 377(14.9%, 49개 PR). 둘 다 같은 커밋과 설정에서 PASS와 FAIL이 섞인 strict flaky다.
- 관측(Chronicle): `cbrd_28403` 실패 115건 중 develop 96건, `cbrd_27287` 실패 74건 중 develop 62건.
- 관측: `cbrd_28403-23`의 NOK 문구는 CBRD-28729([TC][flaky] S2 holder 롤백 뒤 비상 경로 3~6회)의 증상과 같다.
- 추론: 두 TC 모두 시간 차이에 민감한 동시성 시나리오(fault injection, 브로커 send queue)다. 이 PR의 변경(시스템 클래스 행의 OOS 저장)과 관계가 보이지 않는다.
- 반증 조건: 이 PR head에서만 실패율이 뚜렷이 높아지면 다시 분석한다.

#### C. `cbrd_28643` (test_sql)

- 관측: diff는 질의 재작성 출력(`on ? <> ?`)만 다르다. 같은 testcase가 merge-base raw `failed.list`에도 있다. cubrid-tc-health: 최근 14일 93개 PR에서 159회 실패(29.8%), `untriaged_repeated`. 추적 이슈 CBRD-28643(Resolved).
- 추론: optimizer 출력 문제이며 이 PR과 무관하다.

#### D. test_sql_by_cci 327건

- 관측: head와 merge-base의 실패 목록이 327/327 같다. #8899 커밋이 없는 PR #9031(head `28a97b1a3b`)도 같은 327건에 1건을 더해 실패했다. 세 커밋 모두 `cubrid-cci` submodule이 `979c91f32a`다.
- cubrid-tcr: 327건 모두 `known_job` (`sql-by-cci-every-branch-20270108`, develop에서도 실패).
- 추론: develop의 CCI 경로 문제이며 이 PR과 무관하다. test_sql_by_cci는 optional context다.

### 가용성과 다음 단계 판정

- cubrid-tc-health(`pr 8899 --head d2680dc7b3`, 캐시): `all_pr_unrelated=true`, `force_merge_eligible=true`, `likely_new=0`. 단 test_sql_by_cci는 이 판정 범위 밖이다.
- 엔진 PR은 develop보다 52커밋 뒤처져 있다(2026-12-12). merge-tree로는 엔진 충돌이 없다. cubrid-testcases `tc/pr-8899`는 25커밋 뒤처져 있고 충돌이 없다. private-ex `tc/pr-8899`는 42커밋 뒤처져 있고 `cbrd_20683/cases/volume.answer`가 충돌한다(develop `d01a7882b` CBRD-28671이 volume 0을 21.2M→21.0M로 바꿈). 그래서 private-ex#5368이 `CONFLICTING`이다.
- #8845는 아직 OPEN이다.

### cubrid-tcr 기록

- signature 추가:
  - `bug_bts_14565`: `classobj-find-constraint-freed-class` (text `classobj_find_constraint_by_name`)
  - `cbrd_28403`: `cbrd28403-s2-fallback-after-rollback`
  - `cbrd_27287`: `cbrd27287-jdbc-round3-nok`
- link: `bug_bts_14565` → CBRD-28653 `fixed_by`; `cbrd_28403` → CBRD-28729 `tracks` (signature 연결).
- note: `bug_bts_14565`에 CBRD-28779/28653, #9022, 관측 run 3개를 기록.
- `check --ci-attempt test_shell --record` 재실행: record 3건 `added`. `cubrid-tc-health refresh --wait` 완료.
- 제안(승인 필요): `bug_bts_14565`의 `classobj-find-constraint-freed-class`에 fix commit `1283b596bc`를 가진 rule. `cbrd_28403`, `cbrd_27287`의 flaky rule.

### 증거 파일

- head bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/pr-8899/d2680dc7b396df21097778de5cc1e81c038762f7/providers/github-actions/runs/48304880673/attempts/1/` (`test_shell/failures/*/message.txt`, `test_sql/raw/collect/failed.list`, `test_sql/raw/shards/03/linux_sql_64bit_optdebug.xml`, `test_sql_by_cci/summary.json`)
- observation: `.../observations/20261212T083156.310750391Z-1555054-0`
- baseline bundle: `~/.local/share/cubrid-ci-data/github-actions/CUBRID-cubrid/commits/7cba3fe9e4513ad6c695dbe8c3ca7e950ad31e22/providers/github-actions/runs/48336706054/attempts/1/`
- 비교에 쓴 다른 PR: `pr-9030/97693b6fbba9.../runs/48048219788` (bug_bts_14565 core), `pr-9031/28a97b1a3b.../test_sql_by_cci/summary.json`
- Chronicle: `cubrid-tcc 0.3.0`, `sync-data --run 48304880673` (shell, sql). `sync_hint`의 2026-11-30 ~ 12-03 구간은 동기화하지 않았다.
