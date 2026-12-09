https://jira.cubrid.org/browse/CBRD-28277

## Purpose

- PR #7990(OOS)의 최종 리뷰에서 나온 작은 결함 중 5건을 고칩니다. 항목마다 커밋을 하나씩 두었습니다.
- 이 PR의 리뷰(H2SU)에서 나온 손상 slot 처리를 6번으로 더했습니다.
- AS-IS: 정상적인 OOS 회수 재실행이 오류 로그에 거짓 경보를 남깁니다. HA 복제의 드문 오류 경로는 debug 서버를 멈추거나 원래 오류를 덮습니다.
- TO-BE: 정상 경로는 오류 로그를 깨끗하게 유지합니다. 오류 경로는 원래 오류 코드를 돌려줍니다. 잠재 결함은 assert나 오류로 바로 드러납니다.

## Implementation

1. `oos_file.cpp`: 빈 slot은 `spage_get_slot`으로 먼저 확인하고, `spage_get_record`는 slot이 차 있을 때만 부릅니다. 빈 slot에서 `ER_FAILED_ASSERTION`(release)과 `ER_SP_UNKNOWN_SLOTID`가 더 이상 오류 로그에 남지 않습니다.
2. `heap_file.c`, `load_object.c`: VOT(가변 컬럼 offset 표) offset의 하위 2비트는 플래그입니다. 두 writer에 `(offset & OR_VAR_FLAG_MASK) == 0` assert를 넣었습니다. 디스크 형식은 바뀌지 않습니다.
3. `locator_sr.c` `locator_update_index`: `repl_old_key`를 직접 할당했는지 함수 범위에서 기록합니다. `error:` 레이블은 정상 경로와 같은 방식으로 해제하므로, 스택 값을 `pr_free_ext_value`로 해제하지 않습니다.
4. `replication.c`: OOS 복제 레코드의 LSA 큐가 비어 있으면 레코드 버퍼를 해제하고 `ER_REPL_ERROR`를 반환합니다. 이전에는 assert만 있었습니다.
5. `thread_entry.hpp`: 쓰지 않는 `m_skip_end_resource_tracks_in_recycle` 멤버를 지웠습니다. #6778이 지운 멤버를 #7990 병합이 선언만 되살렸습니다.
6. `oos_file.cpp`: 차 있지만 record를 읽을 수 없는 slot(손상된 페이지)의 처리가 바뀌었습니다.
   - base: `spage_get_record`의 `S_DOESNT_EXIST`를 빈 slot으로 보고(`OOS_CHUNK_SLOT_EMPTY`, `oos_chunk_exists`는 "없음") 아무 보고 없이 넘겼습니다.
   - 이 PR: `oos_fix_expected_chunk`와 `oos_chunk_exists`가 `ER_HEAP_OOS_CORRUPTED_RECORD`를 반환합니다. 커밋된 회수(`oos_rv_reclaim_on_postpone`)는 그 chain을 오류 로그에 남기고 건너뛰며, 나머지 chain은 회수합니다(`oos_reclaim_skip_if_permanent`). 서버를 멈추지 않으므로 재시작 recovery가 회수를 다시 실행해도 같은 slot에서 멈추지 않습니다.
   - 삭제 표시 없이 record offset이 0인 slot도 assert 없이 같은 손상 경로로 갑니다. assert가 있으면 debug·optdebug 서버가 재시작마다 그 assert에 걸립니다.
   - delete pass가 tail 쪽 chunk를 지운 뒤에야 손상을 만나는 드문 경우(두 latch 사이에 페이지가 손상됨)에 맞게 skip 로그와 주석을 고쳤습니다.

## Remarks

- debug 빌드에서 `unit_tests/oos` ctest 81개(fixture 포함)가 모두 통과했습니다. release(`RelWithDebInfo`, `-Werror`) 빌드, `cubrid-static-check`(새 지적 0건), license·codestyle 검사도 통과했습니다.
- 새 테스트 바이너리 `test_oos_corrupted_slot`은 자기 DB(`ooscorruptdb`, `setup_isolated_db.sh`/`cleanup_isolated_db.sh`)에서 buffer 페이지의 slot offset을 로그 없이 망가뜨렸다가 되돌립니다. offset 1(페이지 헤더 안)과 offset 0(삭제 표시 없음), 커밋된 회수와 그 재실행을 확인합니다. 6번의 assert를 되살린 debug 빌드에서는 offset 0 테스트가 assert로 중단되는 것을 확인했습니다.
- 새 테스트 `OosEagerDiagnostics.EmptySlotProbeLeavesTheErrorLogClean`은 같은 chain을 두 번 회수하고, 오류 로그에 `ER_SP_UNKNOWN_SLOTID`·`ER_FAILED_ASSERTION`이 없음을 확인합니다. 수정 전 코드에서는 `ER_SP_UNKNOWN_SLOTID`(-46)가 남아 실패했습니다. `ER_FAILED_ASSERTION`은 release 빌드에서만 남으므로, debug 빌드에서 수정을 확인하는 검사는 `ER_SP_UNKNOWN_SLOTID` 검사입니다.
- 3·4번은 HA 오류 경로라 코드로만 확인했습니다. fault injection으로 재현하지는 않았습니다.
- 리뷰에서 지적된 `replication.c`의 `heap_get_class_tde_algorithm` 실패 시 `class_name` 누수는 develop이 이미 고쳤습니다(fcf619e9b6, CBRD-26246 #7374). 같은 수정은 이 PR에서 되돌렸습니다.
- 리뷰어 판단: 2번은 명시적 정렬(`DB_ALIGN`과 패딩) 대신 assert만 넣었습니다. 지금 모든 가변 타입의 디스크 크기가 4의 배수이므로 형식을 바꾸지 않았습니다. 4번의 assert는 debug에 남겼습니다. 큐가 비는 경로가 없으므로, 비면 불변식 위반입니다.
- 제외 항목 6번(STORAGE만 바꾸는 ALTER가 histogram을 지움): 이슈가 가리킨 `do_alter_clause_change_attribute`의 삭제만 막아도 histogram은 지워집니다. `do_alter`가 MODIFY·CHANGE·DROP 대상 컬럼의 histogram을 미리 지우기 때문입니다. histogram 기능의 삭제 정책을 바꾸는 설계 판단이 필요하므로 이 PR에서 뺐습니다.
- 제외 항목(선택): `VFID`를 구조체째 대입할 때의 패딩 복사(memsafety N1)는 체크리스트 밖이라 넣지 않았습니다. 성능 항목은 CBRD-28278에서 다룹니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
