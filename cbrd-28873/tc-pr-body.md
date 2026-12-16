https://jira.cubrid.org/browse/CBRD-28873

Engine PR: https://github.com/CUBRID/cubrid/pull/9287

## 추가한 TC

- `shell/_06_issues/_26_2h/cbrd_28873`: stand-alone 프로세스(`csql -S`)가 데이터 볼륨을 sync한 뒤에만 다음 단계로 넘어가는지 확인합니다.
- LD_PRELOAD 라이브러리(`synctrace.c`)가 write와 fsync 계열 호출의 순서를 기록합니다. 호출의 동작은 바꾸지 않습니다.

| 판정 | DWB | 확인 내용 |
|---|---|---|
| 1 | 켬 | 작업이 성공하고, 검사할 순서(DWB 볼륨 재사용, 실행 중 checkpoint, DWB 볼륨 삭제)가 실제로 발생함 |
| 2 | 켬 | DWB 볼륨을 덮어쓸 때 sync되지 않은 데이터 볼륨 쓰기가 없음 |
| 3 | 켬 | 실행 중 로그 헤더를 쓸 때(checkpoint, archive 정리) sync되지 않은 쓰기가 없음 |
| 4 | 켬 | 마지막 로그 헤더를 쓰고 DWB 볼륨을 삭제할 때 sync되지 않은 쓰기가 없음 |
| 5, 6 | 끔 | 대조군: 같은 작업에서 checkpoint가 발생하고, 로그 헤더를 쓸 때 sync되지 않은 쓰기가 없음 |

서버 모드(client-server)는 넣지 않았습니다. 이 결함은 stand-alone 모드에만 있고, 서버로 컴파일되는 코드는 수정 전후가 같습니다. 서버의 checkpoint가 데이터 볼륨을 sync하는지는 `cbrd_27093` 이 확인합니다.

## 결과

| 빌드 | 수정 전 (5ec2446) | 수정 후 |
|---|---|---|
| debug | 2, 3, 4 NOK, 나머지 OK (2회) | 모두 OK (1회) |
| release | 2, 3, 4 NOK, 나머지 OK (2회) | 모두 OK (3회) |

- stand-alone 모드에서는 스레드 하나가 페이지를 쓰므로 결과가 실행 시간에 좌우되지 않습니다.
- checkpoint 간격은 로그 버퍼 크기보다 작아지지 않으므로 `log_buffer_size` 도 2M로 줄였습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
