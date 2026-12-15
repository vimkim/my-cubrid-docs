# CBRD-26659 OOS shell_heavy 대상 38개 TC 로컬 측정 및 분류표

## 1. 실행 환경 및 검증 요약

- **대상 집합**: `CUBRID/cubrid-testcases-private-ex` PR #5121(`shell_heavy/_40_guava` 38개, PR #5811로 revert됨)
- **TC 리비전**: `oos-shell-heavy` 브랜치 `2bebff193` (`PR #5121` 머지본 `28e9bada6`과 `shell_heavy/_40_guava` 내용 동일)
- **엔진 리비전**: `CUBRID/cubrid` `origin/develop` (`bb02efa3e015dc965b0eba4b97036189a2c15a22`, `optdebug_gcc` 빌드)
- **실행 러너**: `TESTKIT_NATIVE=shell TESTKIT_CONTAIN=1` (`cubrid-testkit dev`, SHA-256 `0f7d1bab7c3e083da42d88b520f6002723cd04bceb1655e4ecd41a6c88f520cf`)
- **시도 디렉토리**: `/home/vimkim/tk/oos38-opt` (`parallel_slots=1`, `scenario_disk=on`, `testcase_timeout_in_secs=180`, `testcase_retry_num=0`)
- **공식 검증 결과 (`testkit-focused.py verify`)**: **PASS (`exit 0`)**
  - **총 38개 실행 / 38 PASS / 0 FAIL / 0 SKIP / 0 TIMEOUT**
  - **총 소요 시간**: `1109.85초` (약 18분 30초)
- **`oos_native` 컴파일 참고**: `oos_native.sh`는 컨테이너 내 `${TMPDIR:-/tmp}/cubrid-oos-native-0`에 첫 호출 시 1회 unity 빌드를 수행하고 이후 TC에서 캐시를 재사용함 (`cbrd_26659_alt_indexed` 26.412초에 1회 컴파일 시간 포함). CI 50샤드 병렬 실행 시 샤드당 첫 OOS TC에서 1회 컴파일 비용(수 초)이 추가될 수 있음.

---

## 2. 시간대별 · 특성별 분포 요약

| 구분 | 개수 | 비고 |
|---|---:|---|
| **30초 이하 (`<= 30s`)** | **23개** | `13.312초` ~ `29.684초` |
| **30초 초과 ~ 60초 이하 (`30–60s`)** | **15개** | `32.124초` ~ `49.813초` (최장 `49.813초`) |
| **60초 초과 (`> 60s`)** | **0개** | 분할/단축 필수 기준(60초) 초과 TC 없음 |
| **180초 타임아웃 (`> 180s`)** | **0개** | 3분 제한으로 kill된 TC 없음 |
| **`optdebug` 필수 의존** | **1개** | `cbrd_26659_tde_wal` (`cubrid_rel`의 `optdebug` 문자열 검사 + `er_log_tde=yes`의 `#if !defined(NDEBUG)` 디버그 로그 검증) |
| **비고 (`log_trace_debug=yes` 설정)** | **2개** | `cbrd_26659_crash_committed`, `cbrd_26659_crash_undo`가 `log_trace_debug=yes`를 설정하나, 기본 `OOS_CRASH_ENCRYPTION=NONE` 실행에서는 `#if !defined(NDEBUG)` 전용 `TRACE REDOING/UNDOING` 분기를 검사하지 않음 |

> **핵심 관찰**: 로컬 `optdebug_gcc` 직렬 실행 기준으로 **38개 전부가 13.3초 ~ 49.8초(모두 1분 미만)**에 통과했습니다. 정규 `gha-ci` `shell` 스위트(8 CPU, `optdebug`, `testcase_timeout_in_secs=1200`) 기준으로 1분 제한에 걸려 `shell_heavy`로 반드시 보내야 하는 TC는 현재 관측상 없습니다. 다만 `develop`에 이미 통합된 6개 TC(`cbrd_26659_cs`, `sa`, `utility`, `vacuum`, `crash`, `unfill`)와 성격이 겹치는 TC를 그대로 다 넣을지, 신규 커버리지 위주로 선별 편입할지는 선택할 수 있습니다.

---

## 3. 전체 38개 TC 측정 및 분류표 (소요 시간 내림차순)

| # | TC 이름 | 카테고리 | 결과 | 시간(초) | optdebug 의존 | develop 6개 대비 | 무엇을 테스트하는지 | 분할/단축 메모 |
|---:|---|---|---|---:|---|---|---|---|
| 1 | `cbrd_26659_fk_key_composite_cascade` | FK Key | PASS | 49.813 | 없음 | 신규 커버리지 | OOS `bit varying` 컬럼을 포함한 복합 FK(`tenant, k`)의 `ON DELETE CASCADE` / `ON UPDATE RESTRICT`, 오류 거부, 세이브포인트/롤백, 인덱스 스캔, `diagdb` `OVERFLOW_KEY`·소유권 검증 | 1분 미만 통과. 단축 시 `tar` 아카이빙/재기동/세이브포인트 단계 조정 가능 |
| 2 | `cbrd_26659_fk_key_composite_delete_null` | FK Key | PASS | 48.799 | 없음 | 신규 커버리지 | OOS 복합 FK(`tenant, k`)의 `ON DELETE SET NULL` 시 부모 삭제 시 자식 키 `NULL` 전이, 인라인/OOS 상태 및 `diagdb` 소유권 검증 | 1분 미만 통과 |
| 3 | `cbrd_26659_fk_payload_single_delete_null` | FK Payload | PASS | 48.186 | 없음 | 신규 커버리지 | 정수 단일 FK + OOS 페이로드(`v`) 테이블에서 `ON DELETE SET NULL` 동작, 오류 거부, 세이브포인트/롤백 및 물리 레코드 `HAS_OOS` 검증 | 1분 미만 통과 |
| 4 | `cbrd_26659_utility_cs` | Utility | PASS | 47.774 | 없음 | `utility`와 상당 부분 중복 | `unloaddb -C` → `loaddb -C` → `compactdb -C` 왕복, `STORAGE` 정책(`FORCE_OUTLINE`/`PREFER_INLINE`), LOB 전송, `diagdb`·`checkdb` 검증 | `develop` `cbrd_26659_utility`가 이미 CS/SA 왕복을 통합 커버함(편입 필요성 검토 대상) |
| 5 | `cbrd_26659_fk_payload_single_default` | FK Payload | PASS | 47.580 | 없음 | 신규 커버리지 | 정수 단일 FK + OOS 페이로드(`v`) 테이블의 기본 참조 무결성(액션 미지정), 부모/자식 DML 거부·롤백 및 `diagdb` 소유권 검증 | 1분 미만 통과 |
| 6 | `cbrd_26659_fk_payload_single_cascade` | FK Payload | PASS | 46.114 | 없음 | `cs` S3보다 심화 | 정수 단일 FK + OOS 페이로드(`v`) 테이블의 `ON DELETE CASCADE`, 세이브포인트/롤백, 커밋 후 자식 행 및 OOS 체인 정리 검증 | 1분 미만 통과 |
| 7 | `cbrd_26659_utility_sa_physical` | Utility | PASS | 46.106 | 없음 | `utility`보다 엄격(CBRD-27424) | `unloaddb -C` → `loaddb -S --no-logging` → `compactdb -C` 후 **로드/컴팩트 직후 물리 OOS 배치(`Has_oos_file=1, Oos_num_recs=4`)**까지 엄격 검증 | `utility_sa`와 경로가 같고 물리 배치 검사만 더 엄격함(중복 정리 가능) |
| 8 | `cbrd_26659_backup_restore` | Utility | PASS | 43.628 | 없음 | `utility`와 상당 부분 중복 | `backupdb -S` 백업 후 DB 디렉터리 파괴 → `restoredb -p` 복원, 행별 `SELECT_RECORD_INFO` `HAS_OOS`·LOB·`diagdb`·`checkdb` 검증 | `develop` `cbrd_26659_utility`의 `backupdb -C`와 상호 보완(SA 백업+파괴 복원) |
| 9 | `cbrd_26659_utility_sa` | Utility | PASS | 43.449 | 없음 | `utility`와 중복 | `unloaddb -C` → `loaddb -S --no-logging` → `compactdb -C` 왕복(`logical_only=true`, CBRD-27424 이전 inline 허용) 검증 | `utility_sa_physical` 및 `develop` `cbrd_26659_utility`에 포함되는 하위 호환 버전 |
| 10 | `cbrd_26659_alt_replace_set` | Alternative Write | PASS | 39.201 | 없음 | `cs` S3보다 심화 | `REPLACE INTO ... SET` 구문으로 inline↔OOS 4가지 크기 전이, 롤백·세이브포인트, `NOT NULL`/도메인/`REC_BIGONE`+OOS 거부, 물리 슬롯 추적 검증 | 1분 미만 통과 |
| 11 | `cbrd_26659_fk_key_composite_restrict` | FK Key | PASS | 38.374 | 없음 | 신규 커버리지 | OOS 복합 FK(`tenant, k`)의 `ON DELETE/UPDATE RESTRICT` 거부, 원자적 다중 행 업데이트/삭제 거부 및 `diagdb` `OVERFLOW_KEY` 검증 | 1분 미만 통과 |
| 12 | `cbrd_26659_alt_replace_select` | Alternative Write | PASS | 35.491 | 없음 | `cs` S3보다 심화 | `REPLACE INTO ... SELECT` 구문으로 소스 테이블 기반 4가지 크기 전이, 롤백·세이브포인트, 오류 거부, 물리 슬롯 추적 검증 | 1분 미만 통과 |
| 13 | `cbrd_26659_gap_recreate` | Coverage Gap | PASS | 35.224 | 없음 | 신규 커버리지 | OOS 테이블 `DROP TABLE` 후 `diagdb`로 OOS 파일 회수 확인, 동일 이름으로 재생성 후 새 테이블·생존 테이블 소유권 및 물리 레코드 검증 | 1분 미만 통과 |
| 14 | `cbrd_26659_fk_payload_composite_noaction` | FK Payload | PASS | 34.121 | 없음 | 신규 커버리지 | 복합 FK(`tenant, k`) + OOS 페이로드(`v`) 테이블의 `ON DELETE/UPDATE NO ACTION`, 오류 거부, 롤백·세이브포인트 및 `diagdb` 소유권 검증 | 1분 미만 통과 |
| 15 | `cbrd_26659_fk_payload_single_noaction` | FK Payload | PASS | 32.124 | 없음 | 신규 커버리지 | 단일 FK + OOS 페이로드(`v`) 테이블의 `ON DELETE/UPDATE NO ACTION`, 오류 거부, 롤백·세이브포인트 및 `diagdb` 소유권 검증 | 1분 미만 통과 |
| 16 | `cbrd_26659_fk_key_composite_update_null` | FK Key | PASS | 29.684 | 없음 | 신규 커버리지 | OOS 복합 FK(`tenant, k`)의 `ON UPDATE SET NULL` 시 부모 키 갱신에 따른 자식 복합키 `NULL` 전이 및 OOS 소유권 검증 | 30초 이하 |
| 17 | `cbrd_26659_alt_indexed` | Alternative Write | PASS | 26.412 | 없음 | 신규 커버리지 | OOS `payload` 컬럼이 PK(`alt_key`)인 테이블에서 `MERGE`·`REPLACE`·`ODKU`, 롤백, 중복키 거부, `iscan` 플랜, `OVERFLOW_KEY` 검증 | 30초 이하 (첫 실행 `oos_native` 컴파일 포함) |
| 18 | `cbrd_26659_record_layout` | Record Boundary | PASS | 24.894 | 없음 | `unfill`보다 심화 | `PREFER_INLINE` 우선순위·다중 컬럼 승격·`noeligible`·`UPDATE` 전후 VOT/24B stub/볼륨 페이지 바이너리 수준 검증 | 30초 이하 |
| 19 | `cbrd_26659_tde_wal` | TDE WAL | PASS | 24.823 | **필수 (`optdebug`)** | 신규 커버리지 | `ENCRYPT=AES`/`NONE` 공존 시 TDE 키스토어, `diagdb -d 1` 알고리즘 헤더, SA `er_log_tde=yes`의 `RVOOS_INSERT/DELETE` WAL 암호화 플래그 로그 검증 | 30초 이하. **`optdebug` 전용이므로 `shell_heavy` 불가(정규 `shell` 적합)** |
| 20 | `cbrd_26659_fk_key_single_restrict` | FK Key | PASS | 24.333 | 없음 | 신규 커버리지 | OOS 단일 FK(`k`)의 `ON DELETE/UPDATE RESTRICT` 거부, 세이브포인트/롤백, `diagdb` `OVERFLOW_KEY` 및 재기동 검증 | 30초 이하 |
| 21 | `cbrd_26659_record_residual` | Record Boundary | PASS | 24.117 | 없음 | `unfill`보다 심화 | 16236B 한계와 16240B/`REC_BIGONE` 거부 시 프리이미지·24B stub 불변 및 `diagdb -d 8` WAL `RVOOS_INSERT` 미증가 검증 | 30초 이하 |
| 22 | `cbrd_26659_crash_committed` | Crash Recovery | PASS | 22.716 | 없음(`NONE` 기본값) | `crash`와 상당 부분 중복 | 커밋된 OOS IUD 후 `cub_server`/`cub_master` `SIGKILL` 크래시·REDO 복구, 저널 증적, `diagdb`·`checkdb` 검증 | 30초 이하 (`log_trace_debug=yes` 설정하나 기본 `NONE` 모드에서는 디버그 트레이스 미검사) |
| 23 | `cbrd_26659_fk_payload_composite_default` | FK Payload | PASS | 22.525 | 없음 | 신규 커버리지 | 복합 FK + OOS 페이로드(`v`) 테이블의 기본 참조 무결성(액션 미지정), 다중 행 거부, 롤백·재기동 검증 | 30초 이하 |
| 24 | `cbrd_26659_fk_key_single_update_null` | FK Key | PASS | 22.085 | 없음 | 신규 커버리지 | OOS 단일 FK(`k`)의 `ON UPDATE SET NULL` 시 부모 OOS 키 변경에 따른 자식 키 `NULL` 전이·인덱스·소유권 검증 | 30초 이하 |
| 25 | `cbrd_26659_fk_key_single_cascade` | FK Key | PASS | 21.751 | 없음 | 신규 커버리지 | OOS 단일 FK(`k`)의 `ON DELETE CASCADE`, 세이브포인트/롤백, 커밋 후 자식 연쇄 삭제 및 `diagdb` `OVERFLOW_KEY` 검증 | 30초 이하 |
| 26 | `cbrd_26659_dml_triggers_reject` | DML | PASS | 20.887 | 없음 | 신규 커버리지 | `BEFORE/AFTER UPDATE` 트리거 + `BEFORE UPDATE ... REJECT` 트리거 조합에서 다중 행 UPDATE 거부 시 부작용·OOS 체인 불변 검증 | 30초 이하 |
| 27 | `cbrd_26659_fk_payload_single_restrict` | FK Payload | PASS | 20.833 | 없음 | 신규 커버리지 | 단일 FK + OOS 페이로드(`v`) 테이블의 `ON DELETE/UPDATE RESTRICT` 거부, 롤백, `diagdb` 소유권 검증 | 30초 이하 |
| 28 | `cbrd_26659_fk_payload_single_update_null` | FK Payload | PASS | 20.738 | 없음 | 신규 커버리지 | 단일 FK + OOS 페이로드(`v`) 테이블의 `ON UPDATE SET NULL` 전이, 세이브포인트/롤백, OOS 소유권 검증 | 30초 이하 |
| 29 | `cbrd_26659_fk_key_single_default` | FK Key | PASS | 20.587 | 없음 | 신규 커버리지 | OOS 단일 FK(`k`)의 기본 참조 무결성, 오류 거부, 세이브포인트/롤백, `diagdb` `OVERFLOW_KEY` 검증 | 30초 이하 |
| 30 | `cbrd_26659_crash_undo` | Crash Recovery | PASS | 19.842 | 없음(`NONE` 기본값) | `crash`와 상당 부분 중복 | 미커밋(open session) OOS IUD + flush fence 후 `SIGKILL` 크래시·UNDO 복구, 저널 증적, `diagdb`·`checkdb` 검증 | 30초 이하 (`log_trace_debug=yes` 설정하나 기본 `NONE` 모드에서는 디버그 트레이스 미검사) |
| 31 | `cbrd_26659_gap_compact_sa_sc` | Coverage Gap | PASS | 18.795 | 없음 | 신규 커버리지 | OOS 컬럼 `DROP` 후 `add_column_update_hard_default=no` 상태에서 `compactdb -S`(SA) 실행 시 OOS→inline 실체화 및 체인/소유권 검증 | 30초 이하 |
| 32 | `cbrd_26659_fk_key_single_cascade_block` | FK Key | PASS | 16.393 | 없음 | 신규 커버리지 | 3단(`parent`→`child` CASCADE→`grandchild` RESTRICT)에서 OOS 단일 FK 부모 삭제가 손자 제약으로 차단되는지 검증 | 30초 이하 |
| 33 | `cbrd_26659_fk_payload_composite_cascade_block` | FK Payload | PASS | 15.874 | 없음 | 신규 커버리지 | 3단(`parent`→`child` CASCADE→`grandchild` RESTRICT)에서 복합 FK + OOS 페이로드 부모 삭제 차단 및 소유권 보존 검증 | 30초 이하 |
| 34 | `cbrd_26659_dml_forms` | DML | PASS | 15.559 | 없음 | `cs`/`sa`보다 심화 | `INSERT VALUES`, `INSERT SET`(inline/multi), outline `DEFAULT`, 표현식, 스칼라 서브쿼리, `INSERT SELECT`별 `HAS_OOS`/물리 슬롯 검증 | 30초 이하 |
| 35 | `cbrd_26659_dml_transactions` | DML | PASS | 15.485 | 없음 | `cs`/`sa`와 유사(더 엄격) | 열린 트랜잭션 내 IUD, `ROLLBACK`, `SAVEPOINT`/`ROLLBACK TO SAVEPOINT`, `COMMIT` 및 `DELETE` 커밋 후 OOS 체인/물리 슬롯 검증 | 30초 이하 |
| 36 | `cbrd_26659_dml_triggers_delete` | DML | PASS | 14.754 | 없음 | 신규 커버리지 | `BEFORE DELETE` 행 트리거 + `AFTER STATEMENT DELETE` 트리거가 별도 테이블에 OOS 값을 기록할 때의 물리 상태·소유권 검증 | 30초 이하 |
| 37 | `cbrd_26659_gap_compact_cs_sc` | Coverage Gap | PASS | 13.364 | 없음 | 신규 커버리지 | OOS 컬럼 `DROP` 후 `add_column_update_hard_default=no` 상태에서 `compactdb -C`(CS) 실행 시 OOS→inline 실체화 및 체인/소유권 검증 | 30초 이하 |
| 38 | `cbrd_26659_gap_compact_cs_cs` | Coverage Gap | PASS | 13.312 | 없음 | `utility`와 유사(`gap` 전용) | 큰 `DEFAULT` 컬럼 추가(`add_column_update_hard_default=no`) 후 `compactdb -C`(CS) 실행 시 inline→OOS 승격 실체화 및 소유권 검증 | 30초 이하 |

---

## 4. 정규 `shell` 편입 판단을 위한 요약 포인트

1. **시간 기준**: 38개 전부 **13.3초 ~ 49.8초**로, `shell_ci.conf`의 1200초 제한은 물론 60초 기준에서도 **분할이 필요한 TC가 0개**입니다.
   - 참고로 `shell/AGENTS.md` 규칙상 한 TC는 DB 생성/서버 기동 비용을 줄이기 위해 시나리오를 합쳐도 무방하지만, 현재 38개는 이미 1분 이내로 쪼개져 있어 그대로 정규 `shell`에 편입해도 CI 샤드 부담이 작습니다(총 직렬 18.5분 ÷ CI 50샤드 ≈ 샤드당 평균 ~22초).
2. **`optdebug` 제약 해결**:
   - `cbrd_26659_tde_wal`은 `optdebug` 전용이므로 `shell_heavy`(release 전용)로 가면 실패할 수밖에 없으며, `optdebug`로 실행되는 **정규 `gha-ci` `shell`**에 넣는 것이 적합합니다(또는 release 빌드에서 `er_log_tde` 디버그 로그 검증을 skip하도록 수정해야 함).
3. **`develop` 기존 6개와의 중복 정리 여지**:
   - **중복도가 높은 후보**: `utility_cs`, `utility_sa`(하위 호환), `crash_committed`, `crash_undo` (이미 `develop`의 `cbrd_26659_utility`, `cbrd_26659_crash`가 핵심 경로를 커버 중; 단, `utility_sa_physical`의 `loaddb -S --no-logging` 후 OOS 물리 배치 검증이나 `oos_subreaper` 기반 크래시 저널 검증을 남길지 여부 선택 가능).
   - **고유 커버리지**: `fk_key_*` (9개), `fk_payload_*` (9개), `alt_*` (3개), `dml_triggers_*` (2개), `dml_forms`/`transactions` (2개), `gap_*` (4개), `record_*` (2개), `tde_wal` (1개).
4. **다음 단계 (확인 후 진행)**:
   - 표에서 정규 `shell`에 편입할 TC 집합과 위치(`shell/_40_guava/` 아래)를 확정하면,
   - `CUBRID/cubrid`에 **TC-only CI-carrier draft engine PR**을 열고, `tc/pr-<N>` 브랜치에 확정된 TC + 공용 helper(`oos_common`, `oos_native` 등)를 `shell/_40_guava/` 경로에 맞게 배치한 뒤 `gha-ci`(`/run shell`)로 CI 환경(release/debug 포함 여부 및 50샤드)까지 검증할 수 있습니다.
