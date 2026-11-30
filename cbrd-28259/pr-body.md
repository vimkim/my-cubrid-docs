https://jira.cubrid.org/browse/CBRD-28259

## Purpose

- `loaddb -C`(서버 측 loaddb)로 파티션에 적재하면 OOS 병합 전 develop보다 약 1.5배 느립니다. 이 변경은 적재 비용을 이전 수준으로 되돌립니다.
- AS-IS: 대상이 파티션이면 HA나 오류 무시 설정과 상관없이 `flush_records ()` 가 행 단위 삽입으로 갑니다. 행마다 system operation을 열고, 파티션 정의를 다시 읽고, 파티션용 scan cache를 새로 만듭니다.
- TO-BE: 파티션도 일반 테이블처럼 처리합니다. HA가 꺼져 있고 무시할 unique 오류가 없으면 한 배치를 `locator_multi_insert_force ()` 한 번으로 넣습니다.

## Implementation

- `src/loaddb/load_server_loader.cpp`
  - `flush_records ()` 는 언제나 `DB_NOT_PARTITIONED_CLASS` 를 넘깁니다. 행 단위 분기 조건은 develop처럼 `insert_errors_filtered || !HA_DISABLED ()` 만 봅니다.
  - `insert_errors_filtered` 는 `--error-control-file` 에 무시할 오류가 하나라도 있으면 참입니다. 이전에는 -670만 보았습니다. 삽입 중에는 unique 위반 말고도 여러 오류가 날 수 있으므로(예: 함수 인덱스 식이 실패하는 -784), 무시할 오류가 있으면 언제나 행 단위로 넣습니다.
  - 행 단위 분기에서 행마다 만들던 `PRUNING_CONTEXT` 를 없애고, develop처럼 `m_scancache` 의 heap과 클래스를 씁니다.
  - 무시할 오류가 있으면 행 단위 분기에서 `SINGLE_ROW_INSERT` 를 씁니다. 그러면 건너뛴 행의 unique 통계(인덱스의 키·OID 수)가 그 행과 함께 롤백됩니다. HA만 켜진 경우는 develop처럼 `MULTI_ROW_INSERT` 를 씁니다.
  - 그 분기만 쓰던 `m_pruning_type` 과, 배치마다 루트 클래스를 찾던 `start_attrinfo ()` 의 코드를 지웁니다.
- `src/transaction/locator_sr.c`, `locator_sr.h`: 더 쓰지 않는 `has_errors_filtered_for_insert ()` 를 지웁니다.
- 이 경로가 필요 없는 이유:
  - 루트 테이블로 들어온 행은 `finish_line ()` 에서 -1395로 거부됩니다(CBRD-27441). 그래서 다른 파티션으로 나눌 행이 없습니다.
  - 각 행이 대상 파티션에 속하는지는 `finish_line ()` 이 배치마다 한 번 읽은 파티션 정의로 이미 검사합니다(-891, -1109).
  - 두 삽입 경로 모두 넣는 클래스, 즉 대상 파티션을 기준으로 OOS 값을 기록합니다. 그래서 OOS 값은 그 파티션의 OOS 파일로 갑니다.

## Remarks

- 오류를 무시하지 않는 적재는 결과 데이터가 바뀌지 않고, 적재 시간과 로그 양만 develop 수준으로 돌아갑니다. `loaddb -S` 는 이 코드를 쓰지 않습니다.
- 일반 테이블도 함께 고쳐지는 기존 문제 두 가지:
  - -670을 무시하고 적재하면 건너뛴 중복 행이 unique 인덱스 통계(`SHOW INDEX HEADER` 의 `Num_oids`/`Num_keys`, `COUNT(*)`)에 남았습니다. 이제 실제 행 수와 같습니다.
  - -670 말고 다른 삽입 오류(-886, -784 등)만 무시하면, 그 오류가 난 행이 있는 배치 전체가 오류 표시 없이 빠졌습니다(예: 1000행 중 중복 10행 → 910행 적재, 실패 0). 파티션은 이전에 늘 행 단위 경로를 썼으므로, 이 PR의 첫 변경에서는 파티션에도 이 문제가 생겼습니다. 이제 그 오류가 난 행만 빠집니다.
- 대신 무시할 오류를 지정한 적재는 언제나 행 단위로 넣고 행마다 통계를 로그에 남기므로, 일반 테이블에서는 develop보다 느릴 수 있습니다(debug 빌드에서 약 20%). 파티션은 base와 같은 행 단위 경로입니다. 오류를 무시하지 않는 적재는 영향이 없습니다.
- 파티션 배치 적재는 일반 테이블처럼 페이지 단위 로그를 쓰고, CDC용 INSERT 보조 로그를 남기지 않습니다.
- debug 빌드에서 확인한 것:
  - OOS로 가는 값이 있는 행을 unload한 뒤 파티션별로 다시 적재했습니다. 값(md5)이 원본과 같고, 각 파티션에만 OOS 파일이 생기며 루트 테이블에는 생기지 않습니다(`SHOW HEAP OOS`). `checkdb` 도 통과합니다.
  - 대상 파티션에 속하지 않는 행은 -1109로 거부됩니다. `--error-control-file` 로 무시하면 그 행만 빠집니다. 루트 테이블 적재는 -1395로 거부됩니다.
  - unique 오류(-670, 또는 `print_key_value_on_unique_error=yes` 에서 -886)를 무시하고 고유 1000행 + 중복 10행을 파티션과 일반 테이블에 적재했습니다. 중복 행만 빠지고, `COUNT(*)` 와 `Num_oids`/`Num_keys` 가 모두 1000입니다. `checkdb` 도 통과합니다.
  - 함수 인덱스(`TO_DATE (s, 'YYYY-MM-DD')`)가 있는 테이블에 잘못된 값 한 행을 섞어 100행을 적재하고 -784를 무시했습니다. 파티션과 일반 테이블 모두 99행이 들어갑니다.
  - ctest 74개가 모두 통과했습니다.
- 성능(release 빌드, CS 모드, HA off, `--no-statistics`): 이슈의 재현 데이터(20만 행, hash 파티션 4개)를 파티션별로 `loaddb -C` 로 적재했습니다. 이 PR의 base(`7bfcaf7c8c`)와 번갈아 5번씩 두 묶음을 측정했습니다.

  | 적재 | base | 이 PR |
  | --- | --- | --- |
  | 파티션 4개 합계(중앙값, 1차 / 2차) | 4.19 s / 3.40 s | 2.18 s / 2.31 s |
  | 파티션 하나(약 5만 행, 1차 중앙값) | 0.87 ~ 1.00 s | 0.48 ~ 0.56 s |

  - 파티션 적재는 1.5 ~ 1.9배 빨라졌습니다. 각 시간에는 loaddb 클라이언트의 시작과 접속 비용이 들어 있습니다.
  - 일반 테이블은 코드 경로가 같고, 따로 측정했을 때 차이가 없었습니다. 측정 호스트는 다른 작업이 함께 돌아 부하가 컸습니다.
- 루트 테이블 적재(CBRD-23296)를 나중에 지원하게 되면 pruning 경로가 다시 필요합니다. 그때는 행마다 새 context를 만들지 말고 배치의 context를 넘기는 방식을 검토해야 합니다.
- CBRD-28075(COPY FROM STDIN)도 같은 분기 조건을 바꿀 예정이므로 조율이 필요합니다.
