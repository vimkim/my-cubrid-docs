https://jira.cubrid.org/browse/CBRD-29064

## Purpose

- `ALTER TABLE ... MODIFY/CHANGE COLUMN`이 컬럼의 값이나 타입을 바꾸지 않아도 그 컬럼의 histogram(옵티마이저가 선택도를 추정할 때 쓰는 값 분포 통계)을 지웠습니다.
- AS-IS: `do_alter()`가 변경 내용을 보기 전에 MODIFY/CHANGE 대상 컬럼의 histogram을 무조건 지웁니다. STORAGE나 INVISIBLE만 바꾸거나 정의를 그대로 다시 써도 histogram이 사라져, 다시 `UPDATE STATISTICS`를 할 때까지 기본 선택도로 plan을 세웁니다.
- TO-BE: 컬럼의 이름, 도메인, 저장된 값 중 하나라도 바뀔 때만 histogram을 지우고, 그 밖의 변경은 histogram을 남깁니다.

## Implementation

- `do_alter()`: histogram 사전 삭제 대상에서 `PT_CHANGE_ATTR`(MODIFY, CHANGE)를 뺐습니다. DROP COLUMN과 RENAME COLUMN은 그대로 지웁니다.
- `do_alter_clause_change_attribute()`: `check_change_attribute()`로 변경 내용을 안 뒤에 지우는 기존 위치가 MODIFY/CHANGE의 유일한 삭제 위치가 됩니다. 새 함수 `is_att_change_histogram_neutral()`이 참이면 지우지 않습니다.
- `is_att_change_histogram_neutral()`: 바뀐 속성이 INVISIBLE, OOS STORAGE 정책, COMMENT, DEFAULT, ON UPDATE뿐이고, 행을 다시 쓰지 않고, 클래스/공유 속성 전환이 없을 때만 참입니다. 이 목록 밖의 속성(타입, 정밀도, 콜레이션, 이름, NOT NULL 추가, 제약 조건, 앞으로 추가될 속성 등)이 바뀌면 지금처럼 지웁니다.
- 이 위치의 삭제를 권한 검사 없이(`AU_SAVE_AND_DISABLE`) 실행합니다. `do_alter()`의 삭제와 같은 방식입니다. 그래서 ALTER 권한만 있고 SELECT 권한이 없는 사용자의 타입 변경도 histogram을 지웁니다. 삭제 오류는 모두 ALTER 실패로 처리합니다. 전에는 잠금 시간 초과 등 일부 오류만 실패로 처리하고 나머지는 무시했습니다.

## Remarks

- 잠금, 로그, 디스크 형식, 카탈로그 형식은 바뀌지 않습니다. 삭제는 기존처럼 `UNIQUE_SAVEPOINT_CHANGE_ATTR` 안에서 실행되므로, 뒤에서 ALTER가 실패하면 histogram 삭제도 함께 롤백됩니다.
- 남은 histogram은 ALTER 뒤에도 옵티마이저가 그대로 읽습니다. 다른 컬럼의 타입을 바꾼 뒤에도 `k = 0`의 선택도가 0.95로 유지되는 것을 로컬에서 확인했습니다.
- 정밀도 증가(`varchar(100)` → `varchar(300)`)는 이론상 histogram을 남겨도 되지만, 인덱스를 다시 만드는 경로라서 지금처럼 지웁니다.

### Test Plan

- 새 SQL TC: `sql/_36_guava/cbrd_29064/cases/cbrd_29064.sql` (13 cases, 연결된 cubrid-testcases TC PR). 수정 전 빌드에서 실패하고 수정 빌드에서 통과합니다.
- 기존 SQL TC `sql/_36_guava/cbrd_26401`, `sql/_36_guava/cbrd_26258`, `sql/_13_issues/_26_2h/cases/cbrd_28745.sql`: 수정 빌드에서 answer 변경 없이 통과합니다.
- shell TC와 unit test는 추가하지 않았습니다. 재기동, HA 복제, 오류 주입이 필요한 검증 항목이 없습니다.
