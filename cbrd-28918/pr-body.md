https://jira.cubrid.org/browse/CBRD-28918

## Purpose

- `max_connection_worker` 는 클라이언트 연결을 처리하는 스레드 수를 정하는 서버 파라미터입니다.
- AS-IS: 이 값이 서버가 쓸 수 있는 코어 수보다 크면 `Value is out of range` 오류가 나고 서버가 시작되지 않습니다. 코어 수에는 CPU affinity와 컨테이너 CPU 한도가 반영되므로, 큰 장비에서 쓰던 `cubrid.conf` 를 작은 컨테이너로 옮기면 서버가 뜨지 않습니다.
- TO-BE: 코어 수보다 큰 값은 코어 수로 조정되고 서버가 시작됩니다. `parallelism` 도 같은 방식으로 조정됩니다.

## Implementation

- `src/base/system_parameter.c` 에서 `max_connection_worker` 의 상한(코어 수)을 없앴습니다.
- 값을 코어 수로 낮추는 코드는 `prm_tune_parameters()` 에 이미 있었습니다. 설정 파일을 읽을 때 하는 상한 검사가 먼저 값을 거부해서 실행되지 않았을 뿐이므로, 이 코드는 바꾸지 않았습니다.

## Remarks

- 서버를 2코어로 제한한 결과입니다.

| `max_connection_worker` | 수정 전 | 수정 후 |
|---|---|---|
| 2 | 시작, 값 2 | 시작, 값 2 |
| 3, 8, 2147483647 | 시작 실패 | 시작, 값 2 |
| 0 | 시작 실패 | 시작 실패 (변경 없음) |

- `parallelism` 과 마찬가지로 조정했다는 메시지는 나오지 않습니다. 실제 값은 `cubrid paramdump` 로 볼 수 있습니다. 그래서 너무 큰 값을 실수로 적어도 오류로 알 수 없습니다.
- 새 shell TC `cbrd_28918` 은 수정 전 debug 빌드에서 3, 8, 2147483647이 NOK이고, 수정 후에는 debug와 release에서 모두 통과합니다. 0을 거부하는지 검사하는 기존 TC `cbrd_27344` 도 debug와 release에서 통과합니다.
- 기존 TC `cbrd_28270` 은 "코어 수보다 큰 값은 서버가 거부한다"는 설명만 고쳤고, debug에서 통과합니다.
- 코어 수는 `taskset` 으로 제한해 시험했습니다. 컨테이너 CPU 한도로는 시험하지 않았습니다.
- 범위 밖: `max_request_concurrency` 와 `max_request_worker` 는 반대로 코어 수보다 작으면 서버가 시작되지 않습니다. [CBRD-29075](https://jira.cubrid.org/browse/CBRD-29075)로 등록했습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
