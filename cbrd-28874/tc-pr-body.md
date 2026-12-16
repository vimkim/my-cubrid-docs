https://jira.cubrid.org/browse/CBRD-28874

## 추가한 TC

- `shell/_06_issues/_26_2h/cbrd_28874`: 데이터 볼륨 sync 실패로 checkpoint가 실패해도 서버 종료가 -829 오류나 중단 없이 끝나는지 확인합니다.
- LD_PRELOAD 라이브러리(`sync_eio_shim.c`)가 데이터 볼륨에 대한 `fsync()`/`fdatasync()` 호출을 세고, 정해진 번호의 호출만 EIO로 실패시킵니다.

| 시나리오 | 실패시키는 호출 | 재시작 시 복구 |
|---|---|---|
| 1 | 없음 (대조군) | 없음 |
| 2 | 종료의 sync, checkpoint의 페이지 sync | 있음 |
| 3 | 종료의 sync, checkpoint의 볼륨 헤더 sync | 있음 |
| 4 | 운영 중 `;checkpoint` 의 sync | 없음 |

시나리오마다 세 가지를 판정합니다.

- a: 의도한 호출이 실패했고 오류가 예상한 순서로 기록됨
- b: 종료가 끝까지 진행됨(-973이 마지막). -829와 새 core 파일이 없음
- c: 재시작 시 복구 여부와 행 수가 예상과 같음

## 결과

| 빌드 | 수정 전 (5ec2446) | 수정 후 (6017e83) |
|---|---|---|
| release | 2b, 3b NOK, 나머지 OK | 모두 OK |
| debug | 2b, 3b NOK, 나머지 OK | 모두 OK (3회) |

- `sync_on_flush_size=10G` 와 checkpoint 간격 설정으로 주기적인 sync를 꺼서 호출 번호가 흔들리지 않게 했습니다.
- 이슈의 경우 2(DWB 볼륨 쓰기 실패)는 서버 종료가 끝나지 않아([CBRD-29023](https://jira.cubrid.org/browse/CBRD-29023)) 넣지 않았습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
