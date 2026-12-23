https://jira.cubrid.org/browse/CBRD-29071

## Purpose

- 같은 트랜잭션에서 INSERT한 행의 LOB(외부 파일에 저장하는 `BFILE`, `CFILE` 값)을 UPDATE한 뒤 롤백해도, UPDATE 전과 똑같이 읽을 수 있게 합니다.
- AS-IS: savepoint까지 롤백하거나 UPDATE 문이 실패하면 행은 이전 파일 경로로 돌아가지만, 파일은 다른 이름으로 남습니다. 롤백과 커밋은 오류 없이 끝나고, 값을 읽을 때 `External file "..." was not found.` 오류가 납니다.
- TO-BE: 롤백할 때 파일도 이전 경로로 정확히 돌아가므로 값을 그대로 읽습니다.

## Implementation

- 원인: UPDATE는 이런 LOB 파일을 복사하지 않고 새 이름으로 옮깁니다. 롤백 함수 `tx_lob_locator_clear ()`는 이전 경로를 알고 있었지만, 그 안의 테이블 이름만 `es_rename_file ()`에 넘겨 이름을 새로 만들었습니다. 그래서 디렉터리와 고유 번호가 이전과 달랐습니다.
- 파일을 지정한 경로로 옮기는 `es_move_file ()`과 `xes_posix_move_file ()`을 추가하고, 롤백이 저장해 둔 이전 경로를 그대로 쓰게 했습니다.
- 파일을 되돌리지 못하면 오류를 남기고 롤백은 계속합니다. 이때 실제 파일 이름을 기억해 두므로, 같은 트랜잭션에서 그 행을 지우거나 전체를 롤백하면 파일도 지워집니다. 커밋한 뒤에 행을 지우면 파일이 남는데, 이는 수정 전에도 같습니다.
- 더는 쓰지 않는 `lob_locator_put_meta ()`, `lob_locator_is_valid ()`, `lob_locator_meta ()`를 지우고 `src/storage/docs/external-storage-lob.md`를 고쳤습니다.

## Remarks

- 트리거가 있는 테이블의 UPDATE는 클라이언트에서 실행되지만 롤백은 같은 서버 함수를 쓰므로 함께 고쳐집니다.
- `es_move_file ()`은 POSIX 저장소만 지원합니다. 서버의 LOB 저장 경로(`elo_copy_with_prefix ()`)도 POSIX만 지원합니다. OwFS는 켤 수 있는 빌드 옵션이 없습니다.
- #9105(CBRD-28725)도 같은 함수를 고치지만 원인이 다릅니다. 두 변경은 충돌 없이 합쳐집니다.

### Test Plan

- 새 SQL TC `sql/_13_issues/_26_2h/cases/cbrd_29071.sql`(6 case): savepoint 롤백, 고유 키 위반, 중첩 savepoint, 트리거가 있는 테이블, `MERGE`와 `ON DUPLICATE KEY UPDATE`. 수정 전에는 6 case 모두 `Error:-1020`으로 실패하고, 수정 후에는 통과합니다.
- `sql/_13_issues/_26_2h` 전체 363개 가운데 358개가 통과합니다. 나머지 5개는 값은 같고 `NUMERIC` 표기(`0E-10`)만 다릅니다. 로컬 CTP가 오래된 버전이라 생긴 차이입니다.
- debug와 release 빌드(standalone 모드)에서 롤백 뒤 파일 이름이 원래대로 돌아오고 남는 파일이 없음을 확인했습니다.
- `ctest`: 107개 가운데 `test_oos_vacuum_server`만 실패합니다. 수정 전 커밋에서도 똑같이 실패하며, #9389가 다루는 테스트입니다.
