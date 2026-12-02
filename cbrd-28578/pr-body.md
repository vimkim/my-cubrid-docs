https://jira.cubrid.org/browse/CBRD-28578

## Purpose

- OOS 값을 INSERT하다가 새 OOS 페이지를 할당할 때, debug 빌드의 `cub_server`가 `page_buffer.c`의 `pgbuf_fix` NEW_PAGE assertion으로 종료하는 결함을 고칩니다. develop CI의 SQL 회귀 테스트(`cbrd_26659_oos_fk_actions.sql`)에서 간헐적으로 발생했습니다.
- AS-IS: OOS 테이블을 DROP하면 그 파일의 bestspace 힌트(빈 공간이 있는 페이지 후보)를 DROP 문장 시점에 지웁니다. 그런데 commit 전에 vacuum이 그 파일의 OOS chain을 지우면서 힌트를 다시 넣을 수 있고, 이 힌트는 파일이 삭제된 뒤에도 남습니다. 같은 VFID를 다시 받은 새 OOS 파일이 이 힌트를 따라가면, 삭제된 파일의 페이지 이미지를 버퍼에 다시 올립니다. 이어서 `file_alloc`이 같은 페이지를 새로 할당할 때 assertion이 걸립니다.
- TO-BE: 파일이 삭제될 때와 VFID가 다시 쓰일 때 힌트를 지우므로, 새 OOS 파일이 삭제된 파일의 힌트를 볼 수 없습니다.

## Implementation

- `file_destroy`: 영구 `FILE_OOS`를 삭제할 때, 섹터를 반납하기 직전에 그 파일의 힌트를 지웁니다(`oos_bestspace_drop_file`). DROP은 vacuum 통보 postpone을 OOS 파일 삭제 postpone보다 먼저 기록하므로(`xheap_destroy`), 이 시점 이후에는 vacuum이 힌트를 더하지 못합니다. 생성 rollback과 `cleanfiledb` 경로도 함께 처리됩니다.
- `oos_create_file_internal`: 새 OOS 파일의 VFID에 남은 힌트를 지웁니다.
- 두 곳 모두 기존 `oos_stats_del_bestspace_by_vfid`를 재사용합니다. 반복 실행해도 결과가 같고, 로그와 페이지를 바꾸지 않습니다. 재시작 후 다시 실행되는 postpone에서도 안전합니다.
- `unit_tests/oos/test_oos_remove_file_server.cpp`에 회귀 테스트 3개를 추가했습니다. 테스트용 확인 함수(`bridge_oos_stats_has_bestspace_for_vfid`)는 unit test 빌드에서만 컴파일됩니다.

## Remarks

- 원인과 재현: DROP 문장과 commit 사이에 vacuum이 OOS chain을 지우도록 세션 순서를 맞추면, 수정 전 빌드에서 3회 모두 같은 assertion이 재현됩니다. vacuum이 DROP 전에 지우는 대조군은 정상입니다. 상세 분석은 JIRA 댓글에 있습니다.

### Test Plan

- 새 회귀 테스트: 수정 전 3개 모두 실패(그중 1개는 CI와 같은 assertion으로 종료), 수정 후 3개 모두 통과
- OOS unit test(`ctest -R oos`, debug): 수정과 관련된 테스트를 포함해 모두 통과. develop에서 `test_oos_vacuum_server.cpp`, `test_oos_real_vacuum_server.cpp`가 컴파일되지 않는 문제는 PR #8895에서 고칩니다. 그 두 파일을 임시로 고쳐 돌린 vacuum OOS 테스트도 모두 통과했습니다.
- SQL: `sql/_36_guava/cbrd_26659/cases` 28개 모두 통과(debug)
- release 빌드(`-Werror`, GCC 11.5): 변경한 `file_manager.c`, `oos_file.cpp`는 경고 없이 컴파일됩니다. 이 로컬 컴파일러에서는 변경과 무관한 기존 파일 일부가 `maybe-uninitialized` 등의 경고로 실패하므로, 전체 release 빌드는 CI에서 확인합니다.
