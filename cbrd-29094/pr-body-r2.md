https://jira.cubrid.org/browse/CBRD-29094

## Purpose

- 서버에는 빠져나온 C++ 예외를 받아 주는 곳이 없습니다. 그래서 메모리 할당 실패가 `std::bad_alloc` 으로 새어 나가면 서버가 abort 합니다. C 코드는 예외가 지나갈 때 쥐고 있던 래치(페이지 잠금)를 풀지 못합니다.
- AS-IS: `cleanfiledb` 는 file tracker 페이지를 래치한 채 `std::unordered_set` 과 `std::unordered_map` 에 삽입합니다. `backupdb` 는 데이터 볼륨을 복사할 reader task 를 `std::bind` 로 만들고, `new` 의 NULL 반환을 검사하지 않습니다. `restoredb` 는 `std::map` 삽입 실패를 처리하지 않습니다.
- TO-BE: 이 경로들은 메모리가 부족하면 `ER_OUT_OF_VIRTUAL_MEMORY` 를 반환하고 래치를 풉니다. 서버는 계속 동작하고, `cleanfiledb` 는 오류를 출력하고 실패로 끝납니다.
- Epic [CBRD-29093](https://jira.cubrid.org/browse/CBRD-29093) 의 첫 PR 입니다. 이후 PR 이 쓸 공통 helper 를 함께 추가합니다.

## Implementation

- `src/base/alloc_error.hpp` (새 파일)
  - `cubmem::catch_alloc_error (f)`: `f` 가 던진 `std::bad_alloc`, `cubmem::bad_block_alloc`, `std::length_error` 를 `er_set` 과 `ER_OUT_OF_VIRTUAL_MEMORY` 로 바꿉니다. 다른 예외는 그대로 통과시킵니다.
  - `cubmem::new_nothrow<T> (...)`: 빌드 모드와 상관없이 실패하면 에러를 설정하고 NULL 을 반환합니다. 서버 모드의 `new` 는 NULL 을 반환하고, SA/CS/ASan 의 `new` 는 throw 합니다. 이 차이를 한 곳에서 처리합니다.
- `file_manager.c`: `file_tracker_item_dump_file` 과 `file_tracker_item_collect_invalid_file` 이 삽입 실패를 에러코드로 반환합니다. 그러면 `file_tracker_map ()` 이 tracker 페이지를 unfix 합니다.
- `network_interface_sr.cpp`, `util_cs.c`: `cleanfiledb` 기본 모드와 `-l` 은 목록 조회 에러를 버리고, 잘린 목록을 출력한 뒤 종료 코드 0 으로 끝났습니다. 이제 서버는 잘린 목록 대신 에러를 보내고, 유틸리티는 오류를 출력하고 실패로 끝납니다. 응답에는 클라이언트(`file_dump_file_list`)가 이미 읽고 있던 에러 코드 자리를 채웁니다.
- `file_io_backup.c`
  - `fileio_start_backup_thread`: reader task 를 모두 만들고 NULL 을 검사한 다음에 push 합니다. 하나라도 만들지 못하면 아무 task 도 시작하지 않고 에러를 반환합니다. task 는 포인터 하나를 캡처한 lambda 로 만들어서 `std::function` 이 따로 할당하지 않습니다.
  - `fileio_restore_volume`: map 삽입이 실패하면 기존 `error` 경로로 갑니다.
- 장애 주입 코드(debug 빌드)를 추가했습니다. 200005 는 tracker 삽입에서 `std::bad_alloc` 을 던지고, 100103 은 마지막 backup reader task 할당을 실패시킵니다.
- `unit_tests/alloc_error`: helper 를 검사하는 Catch2 테스트를 추가했습니다(`UNIT_TEST_ALLOC_ERROR` 옵션).
- `src/AGENTS.md`: helper 사용법과 "래치 구간에서는 throw 할 수 있는 연산을 catch 없이 쓰지 않는다" 규칙을 추가했습니다.

## Remarks

- debug 빌드에서 확인했습니다.
  - `fault_injection_ids=200005` 를 켜고 `cubrid cleanfiledb` 를 기본 모드와 `-c` 로 실행했습니다. 둘 다 `Out of virtual memory` 로 실패했고, 서버는 계속 동작했습니다. 바로 이어서 한 테이블 생성과 인덱스 생성도 성공했습니다. 즉 tracker 래치가 풀렸습니다.
  - `fault_injection_ids=100103` 을 켜고 `cubrid backupdb -C -t 3` 을 실행했습니다. 같은 오류로 실패했고, 서버는 계속 동작했습니다. 그 뒤에 한 조회, 백업, `restoredb` 도 정상이었습니다. core 파일은 생기지 않았습니다.
  - 장애 주입 없이 실행한 cleanfiledb(`-l`, 기본, `-c`), backupdb, restoredb 의 결과는 이전과 같았습니다.
- `ctest` 로 `test_alloc_error` 를 실행했고, 12개 케이스가 모두 통과했습니다. 바뀐 소스 파일은 release 플래그(`-O2 -DNDEBUG -Werror`)로 해당 모드(SERVER/SA/CS) 컴파일 검사를 통과했습니다.
- 리뷰할 부분: helper 의 위치와 이름. 그리고 `catch_alloc_error` 가 `std::length_error` 도 메모리 부족으로 처리하는 것.
- 제한 사항과 후속 이슈
  - `restoredb` 의 map 삽입 실패 경로는 장애 주입으로 검증하지 않았습니다.
  - `push_task` 내부의 queue 할당은 cubthread 쪽 문제라서 [CBRD-29121](https://jira.cubrid.org/browse/CBRD-29121) 에서 다룹니다.
  - tracker 순회 중 `heap_get_class_record` 가 할당할 수 있는 경로는 [CBRD-29116](https://jira.cubrid.org/browse/CBRD-29116) 에서 다룹니다.
  - TDE 키 파일 백업 오류를 무시하는 기존 결함은 이 변경 뒤 메모리 부족에서도 드러납니다. [CBRD-29131](https://jira.cubrid.org/browse/CBRD-29131) 에서 다룹니다.
