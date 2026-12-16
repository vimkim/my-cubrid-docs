https://jira.cubrid.org/browse/CBRD-28874

## Purpose

- checkpoint(변경 내용을 디스크에 내리고 복구 시작점을 기록하는 작업)가 실패할 때, 자기가 잡지 않은 로그 잠금(`LOG_CS`)까지 푸는 문제를 고칩니다. `LOG_CS` 는 같은 스레드가 여러 번 잡을 수 있고, 잡은 횟수만큼 풀어야 합니다.
- AS-IS: 서버 종료 중 데이터 볼륨 sync가 실패하면 `log_final()` 이 `LOG_CS` 를 잡은 채 `logpb_checkpoint()` 를 호출합니다. 이 checkpoint도 실패하면 `log_final()` 의 잠금이 풀립니다. 그 결과 release 빌드는 -829(This mutex lock has been unlocked already) 오류를 기록하고, debug 빌드는 `logpb_flush_header()` 의 assert로 중단됩니다.
- TO-BE: 실패한 checkpoint는 자기가 잡은 `LOG_CS` 만 풉니다. 종료는 -829나 assert 없이 끝나고, 원래의 I/O 오류(-599)는 그대로 기록됩니다.

## Implementation

- `src/transaction/log_page_buffer.c` 의 `logpb_checkpoint()`: 자기 몫의 `LOG_CS` 를 잡고 있는지를 지역 변수 `log_cs_entered` 로 관리합니다. 오류 처리부는 이 값이 false일 때만 `LOG_CS` 를 다시 잡은 뒤 풉니다.
- 기존 오류 처리부는 `LOG_CS_OWN_WRITE_MODE()` 로 판단했습니다. 이 매크로는 호출한 쪽만 잠금을 잡고 있어도 참이어서, 다시 잡지 않고 호출한 쪽의 잠금을 풀었습니다.
- `src/storage/heap_file.c` 의 `heap_bestspace_checkpoint()`: 위 문제를 설명하던 주석 한 문장을 지웠습니다. 동작은 바뀌지 않습니다.

## Remarks

- 새 shell TC `cbrd_28874` 는 `fsync()`/`fdatasync()` 중 정해진 호출만 EIO로 실패시킵니다. checkpoint가 잠금을 잠시 푸는 두 구간(페이지 내리기, 볼륨 헤더 갱신)의 실패, 실패가 없는 종료, 운영 중 checkpoint 실패를 확인합니다.

| 빌드 | 수정 전 | 수정 후 |
|---|---|---|
| release | 12개 판정 중 2개 NOK (두 구간에서 -829) | 모두 OK |
| debug | 12개 판정 중 2개 NOK (두 구간에서 종료가 중단됨) | 모두 OK |

- 기존 TC `cbrd_27093` 도 수정 후 release와 debug에서 통과했습니다.
- 이슈의 경우 2(DWB 볼륨 쓰기 실패)는 release에서 직접 확인했습니다. -829는 사라졌지만 서버 종료가 끝나지 않는 현상은 남습니다. 이 현상은 [CBRD-29023](https://jira.cubrid.org/browse/CBRD-29023)에서 다루며, 그래서 새 TC에 넣지 않았습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
