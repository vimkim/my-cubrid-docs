https://jira.cubrid.org/browse/CBRD-29468

## Purpose

- 같은 트랜잭션에서 테이블을 만들고 첫 OOS(Out-of-row Overflow Storage, 행 밖 오버플로 저장소) 값이나 내부 LOB 값을 넣은 뒤 롤백할 때 보조 파일이 남지 않도록 합니다.
- AS-IS: `heap_oos_find_vfid_internal ()`과 `heap_ovf_find_vfid ()`가 보조 파일(`FILE_OOS`, `FILE_INTERNAL_LOB`, `FILE_MULTIPAGE_OBJECT_HEAP`)을 독립된 최상위 시스템 연산으로 커밋해 힙 헤더에 기록하므로, 힙 생성 자체를 같은 트랜잭션에서 롤백해도 보조 파일이 파일 트래커에 고아로 남습니다.
- TO-BE: `heap_create_internal ()`이 신규·재사용 힙 모두에 논리 언두 레코드 `RVHF_UNDO_CREATE_AUX_FILES`를 남겨, 힙 생성이 롤백되거나 크래시 복구로 취소될 때 힙 헤더에 연결된 보조 파일을 먼저 파괴합니다.

## Implementation

- `src/transaction/recovery.h`, `src/transaction/recovery.c`: `RVHF_UNDO_CREATE_AUX_FILES` (152)를 `RCV_IS_LOGICAL_LOG` 복구 인덱스로 추가하고 언두 함수 `heap_rv_undo_create_aux_files ()`를 등록했습니다.
- `src/storage/heap_file.h`, `src/storage/heap_file.c`: `heap_create_internal ()`에서 `log_sysop_attach_to_outer ()` 직후이자 `vacuum_log_add_dropped_file ()` 직전에 `RVHF_UNDO_CREATE_AUX_FILES`를 기록합니다. 언두 시 아직 유효한 힙 헤더 페이지에서 `ovf_vfid`, `oos_vfid`, `internal_lob_vfid`를 읽어 `RVHF_STATS`로 비우고 언픽스한 뒤 각 파일을 `file_destroy ()`로 제거합니다.
- `src/storage/oos_file.cpp`: `oos_bestspace_drop_file ()`이 `oos_reclaim_forget_file ()`도 호출해 `file_destroy ()` 시 인메모리 회수 상태(`oos_Reclaim_states`)를 함께 정리합니다.
- `unit_tests/oos/sql/test_oos_sql_crash_recovery.cpp`: 미커밋 `CREATE TABLE`과 OOS/내부 LOB 삽입 직후 크래시 복구 언두(신규 힙 및 재사용 힙)를 검증하는 단위 테스트 2건을 추가했습니다.

## Remarks

- 새 복구 인덱스 `RVHF_UNDO_CREATE_AUX_FILES = 152`가 추가되어, 이 레코드가 기록된 로그를 이전 바이너리로는 복구할 수 없습니다(`disk_compatibility_level`은 변경하지 않았습니다).
- 이미 남아 있는 고아 OOS 파일의 소유 클래스 OID를 다른 테이블이 재사용할 때 `cleanfiledb -c`가 지우지 못하는 후속 문제는 별도 티켓(CBRD-29469) 범위입니다.

### Test Plan

- `Debug` 빌드(`-DUNIT_TEST_OOS=ON -DUNIT_TEST_PAGE_BUFFER=ON -DUNIT_TEST_SPAGE=ON`)에서 `ctest --output-on-failure` 전체 `118/118` 통과(`test_oos_sql_crash_recovery` 신규 크래시 테스트 2건 포함).
- `RelWithDebInfo`(`-Werror`) 빌드 경고 없이 완료.
- 쉘 테스트케이스 `shell/_06_issues/_26_2h/cbrd_29468/cases/cbrd_29468.sh`로 CS/SA 롤백, `SAVEPOINT`, 재사용 힙, `TRUNCATE`, 기존 커밋 테이블 대조군을 `Debug`·`Release` 모두에서 `20/20 OK` 확인(`cubrid spacedb`, `cubrid diagdb`, `cubrid checkdb` 검증 포함).
