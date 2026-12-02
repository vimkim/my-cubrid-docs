https://jira.cubrid.org/browse/CBRD-28567

## Purpose

- 페이지보다 큰 행은 OOS(별도 저장 공간)로 값을 옮겨 저장해야 하지만, 시스템 카탈로그 클래스는 모두 OOS 대상에서 빠져 있어 큰 카탈로그 행이 예전 overflow 형식(`REC_BIGONE`)으로 저장됩니다.
- AS-IS: 긴 view 정의(`_db_query_spec`), 큰 list 파티션(`_db_partition`), 4KiB 페이지에서 열이 많은 테이블(`_db_class`), 긴 trigger·PL/CSQL·histogram 행이 `REC_BIGONE`이 됩니다.
- TO-BE: 클래스 객체(root class)만 `REC_BIGONE`이 되고, 다른 카탈로그 행은 큰 열을 OOS로 옮깁니다. `_db_serial`만 예외로 인라인을 유지합니다.

## Implementation

- `oid_is_oos_excluded_class ()`: OOS에서 빼는 클래스를 root class와 `_db_serial`로 줄였습니다. copy-area·workspace 경로(`locator_finalize_oos_record ()`, `xlocator_force ()`)와 `REC_BIGONE` 거부 조건(`heap_attrinfo_transform_to_disk_internal ()`)이 이 판단을 씁니다.
- catcls 경로: `catcls_insert_instance ()`, `catcls_update_instance ()`, `catcls_update_class_stats ()`가 만든 행을 copy-area 경로와 같은 방식으로 OOS 준비 후 씁니다. 인덱스 갱신은 원래 행을 씁니다.
- `heap_prepare_oos_record ()`: MVCC를 쓰지 않는 클래스(`_db_ha_apply_info`, `_db_collation`)의 행에는 MVCC 플래그를 옮기지 않습니다. 옮기면 헤더 크기가 맞지 않아 assert가 납니다.
- `heap_may_write_bigone ()` (CBRD-27924 debug assert): 허용 대상을 시스템 클래스 전체에서 클래스 객체로 좁혔습니다.
- `_db_serial`을 인라인으로 두는 이유: serial 값 복제는 행 이미지만 보내고 OOS OID는 보내지 않아, OOS 스텁이 있는 serial 행은 HA slave가 적용하지 못합니다. 코멘트가 최대 1,024바이트이므로 serial 행은 한 페이지를 넘지 않습니다.

## Remarks

- 이 PR은 #8845(CBRD-27924) 위에 쌓여 있습니다. #8845 머지 전까지는 그 커밋도 diff에 보입니다. 머지 후 develop으로 rebase합니다. 이 PR의 커밋은 마지막 두 개입니다.
- 디스크 형식은 바뀌지 않습니다. 이전 빌드가 만든 카탈로그 `REC_BIGONE` 행은 기존 코드가 그대로 읽고, 다시 쓰일 때 OOS로 바뀝니다.
- MVCC·vacuum의 `REC_BIGONE` 분기 제거와 저장 형식 revision 상향은 QA 회귀에서 assert가 걸리지 않음을 확인한 뒤 후속 이슈로 진행합니다.

### Test Plan

- debug 빌드, 4KiB·16KiB 페이지, CS·SA 모드: 20KB view 생성·변경, 20KB trigger, 2,000값 list 파티션, 30KB PL/CSQL, 1,000버킷 histogram, 250열 테이블과 `ADD COLUMN`, 최대 길이 코멘트. SQL 오류 0, `cubrid checkdb` 정상, assert 없음.
- 생성 → `ALTER` → 서버 재시작 → `DROP` 후 view 정의 길이, 파티션 pruning, 열 코멘트 값 확인, `cubrid checkdb` 정상.
- HA(master/slave, 4KiB, 같은 변경을 환경 변수로 켠 POC 빌드): 1,024B 코멘트 serial의 `NEXT_VALUE`·`ALTER`·`DROP`과 위 카탈로그 작업을 복제한 뒤 두 노드의 값 일치, `cubrid checkdb` 정상.
