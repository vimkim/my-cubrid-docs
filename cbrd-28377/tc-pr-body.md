https://jira.cubrid.org/browse/CBRD-28377

## Purpose

- CBRD-28377 수정(CUBRID/cubrid#8757)을 검증하는 shell TC를 추가합니다.
- AS-IS: vacuum이 UPDATE가 버린 OOS(행 밖 저장 영역) 값을 회수하다 잠깐 기다림 시간 초과(-1123)를 만나면 서버가 `LOG FATAL ERROR`로 멈췄습니다. 이를 확인하는 TC가 없었습니다.
- TO-BE: TC가 시간 초과를 일부러 일으키고, vacuum이 회수를 다음 실행으로 미루며(-1425) 서버가 계속 살아 있는지, 나중에 회수가 끝나는지 확인합니다.

## Implementation

- `shell/_40_guava/cbrd_28377/cases/cbrd_28377.sh`를 추가합니다(Sub-task, Fix Version guava).
- 40000자 값 20행(OOS 레코드 60개)을 UPDATE하는 동안 debug 빌드에서 장애 주입 1000000으로 회수 중 페이지 고정을 -1123으로 실패시킵니다.
- 확인 1: debug는 -1425가 기록되고 서버 PID가 그대로이며 FATAL ERROR가 없는지, release는 UPDATE 뒤 서버가 살아 있는지 봅니다.
- 확인 2: 장애 주입을 끈 뒤 `t`의 OOS 레코드가 60개로 돌아오는지 봅니다(주입 중에는 118개).
- 확인 3: 20행이 새 값을 가졌는지 봅니다.

## Remarks

- 로컬 결과(cubrid-testkit 단일 TC 실행, CI shell 설정):
  - develop debug: OK 3/3, develop release: OK 3/3
  - #8757 수정만 되돌린 debug 빌드: 확인 1에서 NOK — `OOS reclaim of committed intent failed (error -1123) ... LOG FATAL ERROR`
- 실행 시간은 약 1분입니다.
- 장애 주입 없이 실제 버퍼 부족으로 -1123이 나는 경우(QA shell_long bug_3627)는 다루지 않습니다.
