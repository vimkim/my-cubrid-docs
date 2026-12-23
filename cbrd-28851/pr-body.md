https://jira.cubrid.org/browse/CBRD-28851

## Purpose

- `cubrid addvoldb -p temp`로 추가한 임시 데이터 용도(`DB_TEMPORARY_DATA_PURPOSE`)의 영구 볼륨이 있는 DB에서 `cubrid renamedb`와 `cubrid installdb`가 debug 빌드의 assert로 중단되지 않도록 합니다.
- AS-IS: `logpb_rename_all_volumes_files ()` (`src/transaction/log_page_buffer.c`)가 모든 영구 볼륨에 대해 `disk_set_creation (..., logchange = true, ...)`를 호출합니다. 임시 데이터 용도 영구 볼륨의 헤더는 `PGBUF_TEMP_LSA`를 유지하므로 `log_can_skip_undo_logging ()`의 `assert (false)`에 걸려 프로세스가 중단됩니다(release 빌드는 로깅을 건너뛰어 통과).
- TO-BE: 오프라인 리네임 경로에서 `disk_set_creation ()`을 `logchange = false`로 호출해 debug와 release 빌드 모두에서 정상 완료됩니다.

## Implementation

- `src/transaction/log_page_buffer.c`: `logpb_rename_all_volumes_files ()`에서 `disk_set_creation ()` 호출의 `logchange` 인자를 `true`에서 `false`로 변경하고, OS 파일 이름 변경 실패 후 이전 파일을 다시 마운트할 때 볼륨 헤더 이름도 `from_volname`으로 되돌리도록 보완했습니다.

## Remarks

- 안전성: `logpb_rename_all_volumes_files ()`는 오프라인 단독 실행(SA) 전용이며, 볼륨 루프 진입 전에 아카이브 로그와 이전 백업 정보를 지우고, 각 볼륨마다 `disk_set_link (..., logchange = false, ...)` 호출 뒤 변경된 페이지를 기록(`pgbuf_flush_all ()`, `dwb_synchronize ()`, `pgbuf_invalidate_all ()`)하고 OS 파일 이름을 변경한 뒤 종료 시 디스크에 동기화합니다. 따라서 `RVDK_CHANGE_CREATION` 언두/리두 로깅 없이도 기존 `copydb`/`restoredb`/`log_recreate`와 동일하게 디스크 반영이 보장되며, 임시 데이터 용도 영구 볼륨 헤더의 `PGBUF_TEMP_LSA`도 그대로 유지됩니다.
- 호환성: `RVDK_CHANGE_CREATION` 복구 인덱스와 복구 함수(`disk_rv_undoredo_set_creation_time ()`)는 기존 로그 복구 호환성을 위해 유지했습니다.
- 검증:
  - debug 빌드(`-DENABLE_ASSERT` / `Debug`)에서 신규 shell TC(`shell/_06_issues/_26_2h/cbrd_28851`)가 수정 전 assert(`rc=254`)로 실패하고, 수정 후 6개 시나리오(`renamedb`, 다중 볼륨 연쇄, `renamedb -i`, `installdb`, 리네임 후 서버 기동·정렬·`addvoldb -C`, `-p data` 대조군) 모두 통과했습니다.
  - 기존 관련 shell TC(`itrack_10005`, `installdb_10001`)도 debug 빌드에서 통과했고, Clang 19 release 빌드(`RelWithDebInfo`, `-DNDEBUG -Werror`)에서도 신규 TC 6개 시나리오가 모두 통과했습니다.
