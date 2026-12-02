https://jira.cubrid.org/browse/CBRD-27924

## Purpose

- standalone compactdb(`compactdb -S`)가 행을 현재 representation으로 다시 쓸 때 OOS 배치 정책을 건너뛰었습니다. 일반 UPDATE와 CS compactdb(`compactdb -C`)는 같은 행을 OOS로 나눠 저장합니다.
- AS-IS: 3000B 값에 lazy default 2500B 컬럼을 더한 행은 5540B inline 행이 됩니다. default가 21000B이면 행이 `REC_BIGONE`(여러 페이지 overflow 레코드)이 됩니다. 이미 OOS에 있던 값은 다시 inline으로 돌아옵니다. OOS 후보가 없는 큰 행도 `REC_BIGONE`으로 저장됩니다.
- TO-BE: SA compactdb는 UPDATE와 같은 attribute layer로 행을 배치합니다. 세 경로의 저장 결과(레코드 유형·길이·OOS 레코드)가 같습니다. `REC_BIGONE`이 필요한 사용자 클래스 행은 거부합니다.

## Implementation

- `compactdb_sr.c`: `xboot_compact_rewrite_instance`(SA_MODE 전용)를 추가했습니다. 클라이언트는 다른 SA 서버 호출처럼 서버에 진입하는 스텁 `boot_compact_rewrite_instance`(`network_interface_cl.c`)로 부릅니다. 그래서 컬렉션 안의 참조도 OID로 읽혀 삭제된 참조가 NULL이 됩니다. 저장된 행을 `heap_attrinfo_read_dbvalues`로 읽고, 삭제된 객체 참조를 NULL로 바꾸고, `locator_attribute_info_force`로 제자리 갱신합니다. CS compactdb와 같은 경로라서 OOS demotion, `ER_HEAP_OOS_OVERPASS_MAXOBJ_SIZE` 거부, 인덱스 갱신, 이전 버전만 참조하던 OOS chain 회수가 함께 적용됩니다.
  - 한 행의 쓰기는 시스템 연산 하나로 묶습니다. 실패하면 abort해서 그 행의 OOS·heap·인덱스 변경을 되돌리고, 성공하면 트랜잭션에 붙입니다(loaddb와 같은 방식).
  - 바꿀 참조가 없고 이미 마지막 representation인 행은 쓰지 않습니다(CS 경로와 같은 조건).
  - FK는 검사하지 않습니다(`not_check_fk = true`). 다시 쓰기는 키 값을 바꾸지 않고, `loaddb -S`는 FK 검사 없이 적재하므로 부모 없는 행이 있을 수 있습니다. 이전 SA 경로도 검사하지 않았습니다.
- `compactdb.c`: `desc_obj_to_disk` + `heap_update_logical` 직접 호출과 그 보조 함수(`Diskrec`, `update_indexes` 등)를 지우고 위 함수를 부릅니다.
  - 거부된 행은 OID(메시지 카탈로그)와 오류를 출력하고 utility 로그에도 남기며 실패로 셉니다. 그 클래스의 이전 representation은 지우지 않습니다. 다른 클래스의 실패는 영향을 주지 않습니다.
  - 실패한 행이 있으면 pass 2(주소 회수)를 건너뜁니다. 다시 쓰지 못한 행이 삭제된 객체를 계속 참조할 수 있어서, 그 주소를 재사용하게 두면 참조가 엉뚱한 행을 가리킵니다.
  - `updated_flag`를 행마다 초기화해서, 이전 representation 행 뒤의 행까지 다시 쓰지 않습니다.
- `heap_file.c`: `heap_insert_handle_multipage_record`, `heap_update_home`, `heap_update_relocation`, `heap_update_bigone`의 큰 레코드 분기에 debug assert를 넣었습니다. 조건은 `OID_ISNULL (class_oid) || oid_is_system_class (class_oid)`입니다. delete 두 분기는 넣지 않았습니다.

## Remarks

- 수정 전(base `7bfcaf7c8c`)과 수정 후를 같은 fixture로 비교했습니다(16KB page, debug 빌드). 수정 후 SA 결과는 UPDATE·CS와 같습니다.

  | fixture | 수정 전 SA | 수정 후 SA = UPDATE = CS |
  |---|---|---|
  | 3000B + lazy 2500B | HOME 5540B, OOS 0 | HOME 2556B, OOS 1 |
  | 3000B + lazy 21000B | BIGONE, OOS 0 | HOME 3056B, OOS 2 |
  | OOS 10000B + lazy INT | HOME 10032B, OOS 0 | HOME 48B, OOS 1 |
  | FORCE_INLINE 10000B + 8000B | BIGONE, 종료 0 | 거부, HOME 유지, 종료 1 |

- 새 shell TC `cbrd_27924`가 위 비교와 값, 컬렉션·일반 참조의 삭제된 참조 정리, 거부된 행이 있을 때 pass 2 건너뛰기, 부모 없는 FK 행의 다시 쓰기, 불필요한 다시 쓰기 없음, checkdb를 확인합니다. 수정 후 debug 빌드에서 30개 항목이 모두 OK이고 assert는 없었습니다. base에서는 검사 2, 3, 4, 6이 NOK입니다.
- 쓰기 뒤의 실패를 임시 빌드로 일부러 만들었을 때, 실패한 행은 원래 레코드와 OOS chain 그대로 남았습니다.
- debug 빌드에서 ctest(`unit_tests/oos` 포함)가 모두 통과했습니다. SQL·shell 전체 회귀는 CI로 확인합니다.
- 리뷰어 판단: 거부된 행은 건너뛰고 보고하며 compactdb는 실패 상태로 끝납니다. compact 전체를 중단하지는 않지만 pass 2는 건너뜁니다. 그런 행이 남아 있으면 DB 전체 compactdb도 매번 pass 2를 건너뜁니다. 그 행을 뺀 클래스 목록으로 돌리면 주소가 재사용될 수 있는데, 참조하는 클래스를 빼고 돌릴 때와 같은 기존 성질입니다.
- 리뷰어 판단: 원래 `gap_compact_sa_cs`는 PR #8128 TC 브랜치에서 framework와 함께 지워져 그대로 실행하지 않았습니다. 같은 물리 기대값을 새 TC로 확인합니다.
- TODO: 이 결과를 CBRD-26659에 연결합니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
