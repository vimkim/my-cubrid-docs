### 처리 방향: 제품 코드는 만들지 않고 CBRD-28536 후속 POC로 이관

**결정**: 이 이슈에서는 `_db_histogram` OOS 허용을 제품 코드로 만들지 않습니다. 코드 반영은 CBRD-28536 후속 POC의 Phase 1(workspace 경로 시스템 클래스의 OOS 제외 해제)에 포함합니다.

**이유**
- CBRD-28536은 OOS 제외를 클래스 객체(rootclass) 하나로 좁히는 방향이고, Phase 1에서 `_db_histogram` 을 포함한 workspace 경로 시스템 클래스의 제외를 함께 해제합니다.
- 이 이슈에서 `_db_histogram` 만 먼저 열면, 같은 제외 판단 코드를 두 번 고치고 두 번 리뷰하게 됩니다.
- `UPDATE STATISTICS` 는 자주 실행되지 않아, WAL 절감을 먼저 내보낼 만큼 급하지 않습니다.

**CBRD-28536 으로 넘기는 것**
- `_db_histogram` 고유 검증(lockless 조회, 반복 통계 갱신 비용, vacuum 회수): 완료. 위 결과 댓글과 CBRD-28536 본문 §6에 정리했습니다.
- 시스템 클래스 OOS 제외 판단을 한 곳으로 모은 함수(`oid_is_oos_excluded_class`)와 측정 방법(저장 형태, WAL, page fetch, cold read).

**선행 조건**: OOS 클라이언트 fetch에서 chunk를 두 번 읽는 문제는 CBRD-28550 에서 수정합니다.

**이 이슈의 종료**: CBRD-28536 의 후속 POC 서브태스크가 생기면 그 이슈와 링크를 걸고 Resolve without fix 로 닫습니다. 후속 POC가 보류되거나 크게 늦어지면, 이 이슈를 `_db_histogram` 만 여는 작은 변경으로 다시 진행할 수 있습니다.
