https://jira.cubrid.org/browse/CBRD-26659

## Purpose

- OOS 비HA 기능 중 `develop`의 기존 6개 통합 shell TC가 다루지 않는 영역을 정규 `shell/_40_guava/`에 편입합니다.
- AS-IS: 38개 OOS shell TC가 [PR #5121](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5121)을 통해 `shell_heavy`에 들어갔으나 `shell_heavy`는 debug/optdebug 빌드를 테스트하지 않아 [PR #5811](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5811)로 되돌려졌고, 로컬 측정 결과 38건 모두 50초 미만(13.3~49.8초)에 실행됩니다.
- TO-BE: 기존 `shell/_40_guava/cbrd_26659/*`와 중복되는 5건(`cbrd_26659_utility_cs`, `cbrd_26659_utility_sa`, `cbrd_26659_utility_sa_physical`, `cbrd_26659_crash_committed`, `cbrd_26659_crash_undo`)을 제외한 33건을 정규 `shell/_40_guava/`에 추가하고, `cbrd_26659_tde_wal`은 release 빌드에서도 실행되도록 보강합니다.

## Implementation

- `shell/_40_guava/` 아래에 OOS 비HA shell TC 33건과 공용 컨트롤러·헬퍼(`oos_alternative/`, `oos_common/`, `oos_coverage_gaps/`, `oos_dml/`, `oos_fk_common/`, `oos_native/`, `oos_record_boundaries/`, `oos_utility/`)를 추가했습니다.
  - FK Key 9건 (`cbrd_26659_fk_key_*`): 단일/복합 OOS 키와 `BTREE_OVERFLOW_KEY`, `cascade`/`cascade_block`/`default`/`restrict`/`delete_null`/`update_null` 액션
  - FK Payload 9건 (`cbrd_26659_fk_payload_*`): 단일/복합 FK + OOS 페이로드와 `cascade`/`cascade_block`/`default`/`noaction`/`restrict`/`delete_null`/`update_null` 액션
  - Alternative Write 3건 (`cbrd_26659_alt_indexed`, `cbrd_26659_alt_replace_select`, `cbrd_26659_alt_replace_set`)
  - DML·트리거 4건 (`cbrd_26659_dml_forms`, `cbrd_26659_dml_transactions`, `cbrd_26659_dml_triggers_delete`, `cbrd_26659_dml_triggers_reject`)
  - Coverage Gap 4건 (`cbrd_26659_gap_compact_cs_cs`, `cbrd_26659_gap_compact_cs_sc`, `cbrd_26659_gap_compact_sa_sc`, `cbrd_26659_gap_recreate`)
  - Record Boundary 2건 (`cbrd_26659_record_layout`, `cbrd_26659_record_residual`)
  - TDE WAL 1건 (`cbrd_26659_tde_wal`), 오프라인 파괴 복원 1건 (`cbrd_26659_backup_restore`)
- `shell/_40_guava/cbrd_26659_tde_wal/cases/cbrd_26659_tde_wal.sh`는 `cubrid_rel`이 `debug`/`optdebug`일 때만 `er_log_tde=yes`의 디버그 전용 WAL 로그(`tde_observe.sh wal`)를 검사하고, `release` 빌드에서는 해당 디버그 로그 검사만 건너뛴 채 SA DML·키스토어·파일 헤더·값·`HAS_OOS`·재기동 검증을 계속 수행하도록 수정했습니다.
- 정규 `shell`에서 쓰지 않는 `shell_heavy` 전용 파일(`oos_crash.sh`, `pr8128-transfer.tsv`, `oos_common/README.md`)은 제외했습니다.

## Remarks

- 엔진 `develop` (`bb02efa`) 기준 로컬 CTP(`cubrid-testkit` containment) 검증 결과:
  - `optdebug` 전체 38건 직렬 실행(180초 제한): **38 PASS / 0 FAIL / 0 SKIP** (13.3초 ~ 49.8초, 총 1109.85초)
  - `shell/_40_guava/` 배치 후 `optdebug` 재검증: `cbrd_26659_tde_wal` PASS (`RVOOS_DELETE`/`RVOOS_INSERT` WAL 암호화 플래그 확인), `cbrd_26659_gap_compact_cs_sc` PASS
  - `release` 대표 검증: `cbrd_26659_tde_wal`, `cbrd_26659_alt_indexed`, `cbrd_26659_fk_key_single_default`, `cbrd_26659_record_layout` 모두 PASS
