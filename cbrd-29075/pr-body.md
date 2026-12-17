https://jira.cubrid.org/browse/CBRD-29075

## Purpose

- `max_request_concurrency` 는 요청을 동시에 처리하는 slot 수, `max_request_worker` 는 요청 처리 스레드 수의 상한입니다.
- AS-IS: 두 값의 하한이 서버가 쓸 수 있는 코어 수입니다. 코어 수보다 작은 값을 주면 `Value is out of range` 오류가 나고 서버가 시작되지 않으며, `SET SYSTEM PARAMETERS` 도 거부합니다. 코어 수에는 CPU affinity와 컨테이너 CPU 한도가 반영되므로, 4코어에서 쓰던 `max_request_concurrency=4` 가 8코어에서는 서버를 멈춥니다.
- TO-BE: 코어 수보다 작은 값은 코어 수로 올라가고 서버가 시작됩니다. `SET SYSTEM PARAMETERS` 도 받아들입니다. 0 이하는 그대로 거부합니다.

## Implementation

- `src/base/system_parameter.c`: 서버 빌드의 두 하한을 1로 바꿨습니다 (standalone/client 빌드와 같음). `prm_tune_parameters()` 는 slot daemon과 같은 조정 규칙(`cubthread::tune_request_parameters()`)으로 두 값을 코어 수 이상으로 올리고, `max_request_worker` 를 `max_request_concurrency` 이상으로 맞춥니다.
- worker pool은 `max_request_concurrency` 를 코어별로 나눠 주므로 코어마다 1개 이상이 필요합니다. 실행 중 변경을 적용하는 slot daemon은 이미 값을 코어 수로 올리고 있었습니다. 시작할 때만 하한 검사로 거부해서 두 경로가 달랐습니다.
- `src/thread/concurrency_slot.cpp`: slot daemon의 조정 규칙을 `cubthread::tune_request_parameters()` 로 꺼냈습니다. 코어 수를 인자로 받아 unit test로 검사할 수 있습니다. daemon은 조정한 값이 이미 적용된 값과 같으면 worker pool을 다시 조정하지 않습니다. 같은 값을 반복해 `SET` 해도 pool의 확장 상태가 초기화되지 않습니다.
- `src/connection/server_support.c`: pool에 넘기는 `max_request_concurrency` 가 코어 수 이상인지 assert로 확인합니다.

## Remarks

- 서버를 8코어로 제한한 결과입니다 (debug).

| 설정 | 수정 전 | 수정 후 |
|---|---|---|
| `max_request_concurrency=4`, `=7` | 시작 실패 | 시작, 값 8 |
| `max_request_worker=4` | 시작 실패 | 시작, 값 20 (`max_request_concurrency` 기본값) |
| `SET SYSTEM PARAMETERS 'max_request_concurrency=4'` | 오류 | 성공, 값 8로 조정 |

- 조정했다는 메시지는 나오지 않습니다 (`max_request_worker`, `parallelism` 과 같음). 실제 값은 `cubrid paramdump` 로 볼 수 있습니다.
- 새 shell TC `cbrd_29075`: 시작할 때와 `SET SYSTEM PARAMETERS` 로 바꿀 때 값이 코어 수로 올라가는지 확인합니다. 수정 전 debug 빌드에서 NOK 7개 (시작 실패 2, `SET` 거부 2, 값이 바뀌지 않음 3), 수정 후 debug와 release에서 20/20 OK입니다.
- 새 unit test `unit_tests/system_parameter/test_request_parameters.cpp`: 조정 규칙을 TC가 만들 수 없는 코어 수(1~80)로 검사합니다. `test_system_parameter.cpp` 에는 두 파라미터의 범위 [1, 4000] 검사를 더했습니다.
- 코어 수는 `taskset` 으로 제한해 시험했습니다. 컨테이너 CPU 한도로는 시험하지 않았습니다.
- 매뉴얼(`CUBRID/cubrid-manual`)에는 두 파라미터 설명이 아직 없어 고칠 곳이 없습니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
