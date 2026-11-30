댓글에서 정해 달라고 하신 세 가지를 설명의 "Analysis 결정" 섹션에 정리했습니다.

- 방안: -1123을 그대로 돌려주지 않고 새 오류 `ER_VACUUM_OOS_RECLAIM_DEFERRED`(-1425)로 바꿔 넘깁니다. CBRD-27933의 `ER_VACUUM_OOS_LOOKUP_DEFERRED` 와 같은 방식이고, assert는 이 코드 하나만 추가로 허용합니다. 미루는 오류는 page fix 단계의 버퍼 프레임·페이지 latch 대기 시간 초과와 메모리 부족(-1123, -1082, -836, -76, -72, -3)입니다.
- postpone 경로(`oos_rv_reclaim_on_postpone ()`): 이 이슈에서는 fail-stop을 유지합니다. 그 자리에서 다시 시도하려면 OOS-ADR-0008 개정이 필요해 후속 이슈로 다룹니다.
- fault injection 시험: 수정 전에는 `LOG FATAL ERROR` 로 서버가 멈췄습니다. 수정 후에는 블록을 미룬 뒤 다시 처리해 chain을 모두 회수했고, 서버는 계속 돌았습니다. 단위 시험 `test_oos_real_vacuum_reclaim_fault` 로도 확인했습니다.

PR: [CUBRID/cubrid#8757](https://github.com/CUBRID/cubrid/pull/8757)
