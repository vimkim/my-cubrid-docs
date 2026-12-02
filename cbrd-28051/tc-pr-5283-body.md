http://jira.cubrid.org/browse/CBRD-28051

Engine PR: CUBRID/cubrid#8844

엔진 PR은 고정 길이 부분만으로 최대 레코드 크기를 넘는 테이블을 CREATE/ALTER 시점에 -1428로 거부합니다. 이 검사가 서버에 최대 레코드 크기를 한 번 묻기 때문에, 클라이언트 요청 히스토그램을 비교하는 기존 shell TC의 답지에 한 줄이 늘어납니다. 새 TC는 없습니다(이 엔진 PR의 새 TC는 sql TC로, CUBRID/cubrid-testcases#4582에 있습니다).

## 변경된 기존 TC

- `shell/_06_issues/_17_1h/cbrd_20145_1/cases/histogram.answer` (+1 -0). 스크립트(`cbrd_20145_1.sh`)와 다른 답지는 바꾸지 않았고, 판정(verdict)도 그대로입니다.

## 답지 변경

`HEAP_CREATE` 줄 다음에 아래 한 줄이 추가됩니다.

```
HEAP_GET_MAXSLOTTED_RECLENGTH      0 X          0+         0 b,   0.0 s
```

이유: 엔진 PR 이후 CREATE TABLE에서 `check_min_record_size` (`src/object/schema_manager.c`)가 `heap_get_maxslotted_reclength`를 호출하고, 이 함수는 클라이언트-서버 요청 `NET_SERVER_HEAP_GET_MAXSLOTTED_RECLENGTH`(기존 요청, `src/communication/network.h`)를 하나 보냅니다. 그래서 이 TC가 테이블을 만드는 구간의 요청 히스토그램에 이 요청이 나타납니다. 줄의 위치는 요청 enum 순서(`HEAP_CREATE` 다음)를 따르고, 횟수는 다른 줄처럼 `0+`로 마스킹되어 있습니다.

## 빌드별 결과

- 수정 전, develop `fc874e82ad` (엔진 변경 없음): 따로 돌리지 않았습니다. develop에는 CREATE에서 이 요청을 보내는 코드가 없고, develop의 `histogram.answer`(이 줄 없음)가 그 빌드의 출력입니다.
- 수정 후, `492c574637` (debug 빌드): `shell/_06_issues/_17_1h/cbrd_20145_1` **OK 1/1** (native testkit, CTP shell). release 빌드에서는 돌리지 않았습니다.
