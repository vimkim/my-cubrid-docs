https://jira.cubrid.org/browse/CBRD-28254

Engine PR: CUBRID/cubrid#<N>

## Purpose

- CBRD-28254 결함이 다시 생기면 잡아내는 SQL TC를 추가합니다.
- 결함: `DROP COLUMN` 전에 저장된 행으로 복합 인덱스 키를 만들 때, 서버가 OOS 값 크기를 현재 스키마의 컬럼 위치로 읽었습니다. 그래서 키 버퍼를 작게 잡고 그 끝을 넘어 썼습니다. (OOS: 큰 가변 길이 값을 행 밖의 별도 페이지에 두는 저장 방식)
- AS-IS: 수정(CUBRID/cubrid#7990)에는 단위 테스트만 있습니다.
- TO-BE: CTP SQL TC가 DELETE, UPDATE, unique 인덱스, OOS 값 2개 경우를 검사합니다.

## Implementation

- `sql/_36_guava/cbrd_28254/cases/cbrd_28254.sql`과 `answers/cbrd_28254.answer`를 추가합니다.
- 각 Case는 OOS 값이 있는 행을 넣고(`SELECT_RECORD_INFO`로 OOS 저장 확인), 키 컬럼보다 뒤에 선언된 가변 컬럼을 `DROP`한 뒤, `DROP` 전에 저장된 행에 DML을 실행합니다. 그다음 heap 스캔(`using index none`)과 인덱스 조회(`using index ... (+)`) 결과를 함께 출력합니다.
  - Case 1: 복합 인덱스, DELETE
  - Case 2: 복합 인덱스, 다른 키 컬럼 UPDATE
  - Case 3: unique 복합 인덱스, DELETE 후 같은 키 다시 INSERT
  - Case 4: OOS 값 2개(15000, 5000 bytes), DELETE

## Remarks

- 로컬 검증 (develop `7cba3fe9e4` debug 빌드, CTP SQL):
  - 수정이 들어간 빌드: PASS. `sql_by_cci`도 PASS라 `.answer_cci`는 필요하지 않습니다.
  - 수정 한 줄만 되돌린 빌드: FAIL. Case 1 DELETE에서 `-21019` 오류가 나고 `cub_cas`가 비정상 종료합니다.
- `sql/rules/writing-rules.md` 기준 검사: 오류 0, 경고 1. 경고는 `SELECT_RECORD_INFO` 결과를 설명하는 주석으로, 기존 OOS TC와 같은 문구입니다.
