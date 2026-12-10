https://jira.cubrid.org/browse/CBRD-28276

## Purpose

- vacuum 작업이 log block(vacuum이 한 번에 처리하는 로그 묶음)을 끝내지 못하면, vacuum master는 그 블록을 나중에 다시 실행합니다. 메모리 부족이나 OOS 파일 조회 실패처럼 곧바로 다시 나는 오류는 블록 전체를 계속 다시 실행하게 합니다.
- AS-IS: 끝내지 못한 블록을 1초마다 횟수 제한 없이 다시 실행하고, 실행마다 오류 로그를 2줄씩 남깁니다. 오류가 계속되면 블록 하나가 1분에 약 60번 다시 실행됩니다.
- TO-BE: 블록마다 대기 시간을 1초에서 시작해 연속 실패마다 두 배로 늘리고 5분에서 멈춥니다. 오류 로그는 대기 시간이 늘 때만 남습니다.

## Implementation

- `src/query/vacuum_retry_schedule.hpp`(새 파일): 블록별 연속 실패 횟수와 다음 실행 가능 시각을 메모리에 둡니다. 대기 시간은 1s, 2s, 4s, …, 256s, 300s(상수)입니다.
- `src/query/vacuum.c`
  - `vacuum_job_cursor` 는 재시도 블록 하나(`m_retry_blockid`) 대신 이 일정을 씁니다. master 반복이 시작될 때 대기가 끝난 가장 이른 블록으로 돌아가고, 대기 중인 블록은 건너뜁니다. 블록마다 대기가 따로라서 오래 실패하는 블록이 한 번 실패한 다른 블록을 늦추지 않습니다.
  - 블록이 vacuum되면 일정에서 지웁니다. 일정은 메모리에만 있어서 재시작하면 끝내지 못한 블록을 지금처럼 곧바로 다시 실행합니다. vacuum data, 로그, 디스크 형식은 바뀌지 않습니다. 일정은 master 스레드만 쓰므로 새 락도 없습니다.
  - "Processing log block N is interrupted" 오류 로그는 worker 대신 master가 남깁니다. 대기 시간이 늘 때만 ERROR 레벨로 남기고(오류가 계속되면 모두 10줄), 다음 실행까지의 대기와 그 블록의 로그가 남아 있다는 사실을 함께 적습니다. 실패했던 블록이 끝나면 완료 줄을 남깁니다.
- 시험(`unit_tests/oos/`)
  - `test_oos_vacuum_retry_schedule.cpp`: 대기 수열, 5분 상한, 블록별 대기, 로그 줄 수(순수 논리).
  - `test_oos_real_vacuum_server.cpp`: 실제 vacuum에서 계속 실패하는 블록이 0, 1, 3, 7초에 실행되는지, 한 번만 실패한 블록이 약 1초 뒤 끝나는지 확인합니다. `ImmediateFailureRerunsAtMostOncePerSecond` 를 대신합니다.
  - `test_oos_server_crash_recovery.cpp`: 블록이 대기하는 중에 프로세스가 멈춰도 재시작 뒤 그 블록을 다시 실행해 OOS 값을 회수하는지 확인합니다.

## Remarks

- 검증(debug 빌드): `ctest` 94개 모두 통과. 새 back-off 시험은 수정 전 엔진에서 실패합니다(10초에 10회 실행, 간격 약 1초). 수정 후 실행 간격은 1017, 2012, 4016 ms였습니다.
- vacuum 관련 shell TC `cbrd_27780`, `cbrd_27781`, `cbrd_27966`, `cbrd_27966_1` 이 통과했습니다.
- 디버거로 오류를 계속 주입한 비교(기본 로그 설정):
  - 메모리 부족이 계속되는 블록 2개: 60초 동안 블록마다 43회 → 6회 실행, 오류 로그는 모두 172줄 → 24줄.
  - OOS 파일 조회가 계속 실패하는 블록: 75초 동안 21회 → 6회 실행. 주입을 멈추면 두 경우 모두 다음 실행에서 블록이 끝났습니다.
- 영구 오류 블록이 남아 있는 동안 log archive 삭제가 막히는 것은 바뀌지 않습니다. 이번 변경은 그 사실을 로그에 알리기만 합니다.
- 범위 밖: 블록 일부만 다시 실행하는 부분 재실행([CBRD-28819](https://jira.cubrid.org/browse/CBRD-28819)), 커밋된 OOS 회수의 fail-stop(OOS-ADR-0008 결정 3, CBRD-28276에서 별도 결정). OOS bestspace 힌트는 [CBRD-28578](https://jira.cubrid.org/browse/CBRD-28578)(#8903)에서 고쳤습니다.
- [CBRD-27979](https://jira.cubrid.org/browse/CBRD-27979)(#8533)와의 범위 구분
  - #8533이 병합되면 release 빌드의 heap 페이지 오류도 이 재시도 경로로 옵니다. 이 PR은 블록의 재실행 간격과 master가 남기는 "Processing log block N is interrupted" 줄만 다룹니다.
  - #8533이 실패한 페이지마다 남기는 오류 로그(페이지의 오류와 "Vacuum heap page …, error_code=" 줄)는 #8533의 범위입니다. 이 PR은 그 줄을 재실행 횟수가 줄어든 만큼만 줄입니다.
  - 두 PR은 서로를 전제로 하지 않고 충돌 없이 합쳐집니다(#8533 head `a3aa5fbe46` 기준 `git merge-tree`). 두 head(#9124 `d4ef610062`, #8533 `a3aa5fbe46`)를 합친 release 빌드에서 [CBRD-27979](https://jira.cubrid.org/browse/CBRD-27979) 첨부 `vacuum-heap-page-error-v2.sh` 와 #8533의 `UnrelatedRowInSameBlockVacuumedWhileHomePageFixTimesOut`(3.4초)가 통과했습니다. 실패가 계속되는 같은 시나리오에서 블록 재실행 간격은 1, 2, 4, 8, 16, 32초로 늘었고, 재실행마다 페이지별 줄 16개와 "is interrupted" 줄 1개가 남았습니다.
