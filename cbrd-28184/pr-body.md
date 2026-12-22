https://jira.cubrid.org/browse/CBRD-28184

## Purpose

- 엔진 PR CUBRID/cubrid#8630(CBRD-28184)이 SQL trace의 출력 형식을 바꾼 뒤 항상 실패하는 shell TC `cbrd_29127`을 고칩니다.
- AS-IS: 1번 검사가 옛 문구를 찾다가 NOK가 되고, TC가 거기서 끝나 2~9번 검사는 실행되지 않습니다. 조회 결과 행은 맞습니다.
- TO-BE: 새 trace 형식을 읽어 debug 빌드에서 9개 검사를 모두 실행합니다.

## Implementation

- 바뀐 파일은 `shell/_06_issues/_26_2h/cbrd_29127/cases/cbrd_29127.sh` 하나입니다.
- 1번 검사: 여러 행을 묶어 처리하는 page batch를 쓰지 않은 스캔의 문구가 `(batch: no (...))`에서 `(batch skipped: ...)`로 바뀌어, 새 문구를 찾습니다. 설명 블록도 맞춥니다.
- 3, 4번 검사: 실행 계획 쪽에 새로 생긴 `expression programs:` 블록에도 `SCAN (table: ...)` 줄이 나옵니다. 이 줄에는 `readrows`(읽은 행 수)가 없어 값이 비었습니다. `readrows_of`가 통계 줄만 읽게 합니다.
- 검사를 빼거나 기대값을 느슨하게 하지 않았습니다.

## Remarks

| 빌드 | 고치기 전 TC | 이 PR의 TC |
|---|---|---|
| debug (develop `ce85906f2`) | 1번 NOK, 2~9번 실행 안 됨 | OK 9/9, 3회 반복 |
| release (develop `8b3df338a` + CBRD-28849 작업 커밋 3개) | 1번 NOK | OK 1/1 |

- release 빌드에는 fault injection이 없어 원래 1번 검사만 실행합니다.
- 1번만 고치면 debug 빌드에서 3, 4번이 `readrows none`으로 NOK가 되는 것도 확인했습니다.
- `tc/pr-9415`(#6068)에는 이 TC를 CI에서 잠시 빼는 임시 커밋이 있습니다. 이 PR이 머지되면 그 커밋은 필요 없습니다.
