https://jira.cubrid.org/browse/CBRD-27350

## Purpose

- `cubrid spacedb -p` 의 파일 용도별 출력에서 OOS(Out-of-row Overflow Storage, 큰 가변 길이 값을 heap 레코드 밖의 별도 파일에 저장하는 기능) 파일의 공간을 따로 볼 수 있게 합니다.
- AS-IS: `FILE_OOS` 파일 수와 페이지가 `HEAP` 행에 더해져, OOS 증가량과 heap 증가량을 구분할 수 없습니다.
- TO-BE: `HEAP` 과 `SYSTEM` 사이에 `OOS` 행을 출력합니다. `HEAP` 에서 빠진 값이 `OOS` 로 옮겨질 뿐이므로 `-` (전체 합계) 행은 바뀌지 않습니다.

## Implementation

- `SPACEDB_FILE_TYPE` 에 `SPACEDB_OOS_FILE` 을 `SPACEDB_HEAP_FILE` 다음에 추가하고, `file_tracker_item_spacedb ()` 에서 `FILE_OOS` 를 이 항목으로 집계합니다.
- 서버 응답의 pack/unpack (`or_pack_spacedb ()`, `or_unpack_spacedb ()`) 은 `SPACEDB_FILE_COUNT` 개 항목을 순서대로 보내므로 코드 변경 없이 `OOS` 항목도 전달합니다.
- `util_cs.c` 의 행 라벨에 `OOS` 를 추가하고, 라벨 수와 `SPACEDB_FILE_COUNT` 가 다르면 컴파일이 실패하도록 `static_assert` 를 두었습니다.
- 단위 테스트 `unit_tests/oos/test_oos_spacedb.cpp` 를 추가했습니다: OOS 파일이 `HEAP` 이 아닌 `OOS` 로 집계되는지, `TOTAL` 이 다른 항목의 합인지, 응답 pack/unpack 이 모든 항목을 보존하는지 확인합니다.

## Remarks

- 같은 DB 이미지에서 변경 전 `spacedb -S -p --size-unit=PAGE` 의 `HEAP` 행 (41 / 149 / 41 / 2434 / 2624) 이 변경 후 `HEAP` + `OOS` 와 모든 열에서 같았고, `-` 행은 변경 전후가 같았습니다. `OOS` 의 used_pages (66) 는 두 테이블의 `SHOW HEAP OOS` `Oos_num_user_pages` 합 (53 + 13) 과 같았습니다. OOS 파일이 없는 새 DB 에서는 `OOS` 행이 모두 0 입니다.
- `ctest -R test_oos_spacedb`: 3개 테스트 통과 (debug 빌드).
- TC (`tc/pr-<N>`, cubrid-testcases-private-ex). 두 TC 모두 debug 빌드에서 통과했습니다 (15/15 OK, 7/7 OK).
  - 새 shell TC `shell/_40_guava/cbrd_27350`: 행 순서, 새 DB 의 0 값, 합계, OOS 삽입 시 `HEAP` 불변과 `OOS` 증가, `SHOW HEAP OOS` 와의 일치, 모든 `--size-unit`, `-C` 와 `-S` 결과 일치, SA 모드 delete/reinsert 후 일치를 확인합니다.
  - `shell/_29_features_920/issue_11161_volume` 의 답지 4개에 `OOS` 행 (모두 0) 을 추가했습니다. 이 TC 는 OOS 값을 만들지 않으므로 다른 행은 그대로입니다.
- 호환성: 응답에 항목 수나 버전이 없으므로 client 와 server 는 같은 소스로 빌드되어야 합니다. `SPACEDB_FILE_COUNT` 가 다른 client/server 조합은 지원하지 않습니다 (리뷰에서 다른 정책이 필요하면 알려 주세요).
- 범위 밖: CUBRID manual 의 `spacedb -p` 출력 예제 갱신은 manual 저장소에서 따로 진행합니다. `SHOW HEAP OOS` 와 `diagdb -d2` 출력은 바꾸지 않았습니다.
