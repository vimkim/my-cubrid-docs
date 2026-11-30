https://jira.cubrid.org/browse/CBRD-28277

## Purpose

- PR #7990(OOS)의 최종 리뷰에서 나온 작은 결함 중 5건을 고칩니다. 항목마다 커밋을 하나씩 두었습니다.
- AS-IS: 정상적인 OOS 회수 재실행이 오류 로그에 거짓 경보를 남깁니다. HA 복제의 드문 오류 경로는 debug 서버를 멈추거나 원래 오류를 덮습니다.
- TO-BE: 정상 경로는 오류 로그를 깨끗하게 유지합니다. 오류 경로는 원래 오류 코드를 돌려줍니다. 잠재 결함은 assert나 오류로 바로 드러납니다.

## Implementation

1. `oos_file.cpp`: 빈 slot은 `spage_get_slot`으로 먼저 확인하고, `spage_get_record`는 slot이 차 있을 때만 부릅니다. 빈 slot에서 `ER_FAILED_ASSERTION`(release)과 `ER_SP_UNKNOWN_SLOTID`가 더 이상 오류 로그에 남지 않습니다.
2. `heap_file.c`, `load_object.c`: VOT(가변 컬럼 offset 표) offset의 하위 2비트는 플래그입니다. 두 writer에 `(offset & OR_VAR_FLAG_MASK) == 0` assert를 넣었습니다. 디스크 형식은 바뀌지 않습니다.
3. `locator_sr.c` `locator_update_index`: `repl_old_key`를 직접 할당했는지 함수 범위에서 기록합니다. `error:` 레이블은 정상 경로와 같은 방식으로 해제하므로, 스택 값을 `pr_free_ext_value`로 해제하지 않습니다.
4. `replication.c`: OOS 복제 레코드의 LSA 큐가 비어 있으면 레코드 버퍼를 해제하고 `ER_REPL_ERROR`를 반환합니다. 이전에는 assert만 있었습니다.
5. `thread_entry.hpp`: 쓰지 않는 `m_skip_end_resource_tracks_in_recycle` 멤버를 지웠습니다. #6778이 지운 멤버를 #7990 병합이 선언만 되살렸습니다.

## Remarks

- debug 빌드에서 `unit_tests/oos` ctest 74개가 모두 통과했습니다.
- 새 테스트 `OosEagerDiagnostics.EmptySlotProbeLeavesTheErrorLogClean`은 같은 chain을 두 번 회수하고, 오류 로그에 `ER_SP_UNKNOWN_SLOTID`·`ER_FAILED_ASSERTION`이 없음을 확인합니다. 수정 전 코드에서는 `ER_SP_UNKNOWN_SLOTID`(-46)가 남아 실패했습니다.
- 3·4번은 HA 오류 경로라 코드로만 확인했습니다. fault injection으로 재현하지는 않았습니다.
- 리뷰어 판단: 2번은 명시적 정렬(`DB_ALIGN`과 패딩) 대신 assert만 넣었습니다. 지금 모든 가변 타입의 디스크 크기가 4의 배수이므로 형식을 바꾸지 않았습니다. 4번의 assert는 debug에 남겼습니다. 큐가 비는 경로가 없으므로, 비면 불변식 위반입니다.
- 제외 항목 6번(STORAGE만 바꾸는 ALTER가 histogram을 지움): 이슈가 가리킨 `do_alter_clause_change_attribute`의 삭제만 막아도 histogram은 지워집니다. `do_alter`가 MODIFY·CHANGE·DROP 대상 컬럼의 histogram을 미리 지우기 때문입니다. histogram 기능의 삭제 정책을 바꾸는 설계 판단이 필요하므로 이 PR에서 뺐습니다.
- 제외 항목(선택): `VFID`를 구조체째 대입할 때의 패딩 복사(memsafety N1)는 체크리스트 밖이라 넣지 않았습니다. 성능 항목은 CBRD-28278에서 다룹니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
