https://jira.cubrid.org/browse/CBRD-29211

## Purpose

- `cbrd_28802.sh`의 판정 3이 간헐적으로 실패하는 원인은 TC가 아니라 엔진에 있습니다. 같은 serial 쓰기인데 로그 레코드의 길이가 실행마다 달라집니다.
- 서버는 초기화하지 않은 버퍼에 행을 만듭니다. 이때 어떤 컬럼도 쓰지 않는 자리(정렬 패딩, 컬럼이 없는 NULL 표시 비트)에 이전 메모리 값이 남습니다.
- serial 쓰기는 저장된 행과 새 행을 바이트로 비교해 달라진 범위만 로그에 남기므로, 남은 값도 "바뀐 범위"로 기록됩니다.
- AS-IS: NEXT VALUE 한 번의 부분 redo가 보통 16바이트이지만, 남은 값에 따라 24바이트 이상이 됩니다.
- TO-BE: 서버가 만드는 행에서 컬럼이 쓰지 않는 자리는 항상 0이고, 서버가 만든 행에 대한 같은 쓰기는 항상 같은 길이로 기록됩니다.

## Implementation

- `heap_attrinfo_transform_columns_to_disk ()`가 컬럼을 쓰기 전에 가변 오프셋 테이블, 고정 컬럼 영역, NULL 표시 비트를 0으로 채웁니다.
- 디스크 형식과 로그 형식, 복구 코드는 바꾸지 않습니다. 읽는 코드는 이 자리를 보지 않으므로 이미 저장된 행도 그대로 읽습니다.
- 단위 테스트 `test_oos_sql_record_padding`을 추가했습니다. 서로 다른 값으로 채운 두 버퍼에 같은 행을 만들어 결과가 같은지 확인합니다. serial 행과 일반 테이블 행을 모두 검사합니다.

## Remarks

- 이 함수는 INSERT와 UPDATE도 사용하므로 일반 테이블의 행에도 적용됩니다. 행마다 앞부분을 한 번 0으로 채우는 비용이 추가되며, 성능은 따로 측정하지 않았습니다.
- 이전 빌드가 쓴 serial 행에 남은 값이 있거나, `release` 빌드에서 클라이언트가 행을 만드는 `CREATE SERIAL`·`ALTER SERIAL` 직후의 첫 `NEXT VALUE` 쓰기 한 번은 패딩 자리를 0으로 바꾸느라 더 길 수 있습니다.
- TC는 바꾸지 않았습니다. 기존 `cbrd_28802.sh`가 길이가 같은지 이미 검사합니다.

### Test Plan

- `optdebug`에서 짧은 `csql -S` 실행을 반복해 부분 redo 5,056건의 길이를 셌습니다. 수정 전에는 443건이 24바이트였고, 수정 후에는 모두 16바이트입니다.
- `cbrd_28802.sh`: 수정 후 `optdebug`에서 통과했습니다.
- `test_oos_sql_record_padding`: `debug`와 `release`에서 모두 수정 전 실패, 수정 후 통과입니다. `release`에서는 오프셋 테이블의 패딩에도 값이 남는 것을 확인했습니다. `debug`와 `optdebug`의 `PTR_ALIGN`은 이 패딩을 0으로 채웁니다.
- `debug` 전체 `ctest` 108개 중 5개가 실패했습니다. `test_oos_vacuum_server`(CBRD-29089)와 `test_oos_concurrent_insert_1`~`3`(60초 제한 초과와 그 여파)은 수정 전 엔진에서도 똑같이 실패합니다. `test_oos_real_vacuum_latch_timeout_backoff`는 대기 시간이 1ms 모자라 실패했고 재실행에서 통과했습니다.
