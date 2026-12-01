### POC 결과 요약 (`develop` `3d9a7b4ea8` 기준)

**결론**: `_db_histogram.histogram_values` 의 OOS 저장은 정합성 문제가 없습니다. 쓰기 쪽은 WAL이 37~58% 줄고, 읽기 쪽은 CBRD-28550 수정이 들어가면 기존 `REC_BIGONE` 과 비슷합니다. 따라서 CBRD-28550 이후에 `_db_histogram` 만 OOS 제외에서 빼는 방향으로 진행합니다.

**검증 방법**
- 시스템 클래스 OOS 제외 판단을 함수 하나(`oid_is_oos_excluded_class`)로 모으고, `_db_histogram` 만 OOS를 허용했습니다(POC 전용 토글).
- release 빌드, 4KiB/16KiB 페이지, 버킷 300(값 약 8.3KB)/1000(약 47KB), 테이블 5개 x 20컬럼 = 히스토그램 100개.
- page fetch 수는 4회 측정 모두 같았습니다. 실행 시간은 공용 서버 부하로 회차 간 편차가 커서 판단에 쓰지 않았습니다.

**정합성**: debug 빌드에서 `UPDATE STATISTICS` 반복(버킷 1000/300/50 교대)과 질의 재컴파일·값 읽기 3세션을 120초 동시 실행(4KiB/16KiB). 오류 0건, `checkdb` 정상, core 없음. vacuum이 이전 OOS 체인을 회수해 OOS 레코드 수가 계속 늘지 않았습니다.

**측정 결과** (`REC_BIGONE`/inline 대비)

| 항목 | OOS | OOS + CBRD-28550 수정 |
|---|---|---|
| 옵티마이저의 히스토그램 로드 page fetch | +34 ~ +76% | 16K/300: +44%, 나머지: -9 ~ 0% |
| `UPDATE STATISTICS` 1회당 WAL | -37 ~ -58% | 같음 |
| `histogram_values` 를 읽지 않는 스캔(`db_histogram` 뷰) | -98% | 같음 |
| 전체 페이지 수 | 16K/300: -39%, 4K/1000: +8%, 나머지 같음 | 같음 |
| `UPDATE STATISTICS` 실행 시간 | 측정 편차 안에서 차이 없음(테이블 샘플링이 대부분) | 같음 |

**해석**
- 읽기 퇴행의 대부분은 OOS 공통 문제입니다. 클라이언트 fetch에서 OOS 확장이 chunk를 모두 읽은 뒤에야 copy area 부족을 알고 `S_DOESNT_FIT` 을 반환해, 재요청 때 체인을 다시 읽습니다. CBRD-28550 으로 분리했습니다.
- 남는 퇴행은 16KiB 페이지 + 기본 버킷 300처럼 값이 페이지보다 작지만 OOS 기준(약 4KB)보다 큰 경우입니다. 기존에는 한 페이지 inline이고, OOS에서는 home 페이지와 chunk 페이지를 읽습니다. 통계가 바뀐 뒤 클라이언트당 한 번, 히스토그램당 약 2 page fetch 차이입니다.
- WAL 감소 이유: OOS chunk insert의 undo는 VFID뿐이고, vacuum의 chunk 삭제는 이미지 없는 redo입니다. overflow 경로는 페이지 이미지 redo와 undo 이미지를 남깁니다.
- 반복 갱신 직후에는 이전 체인이 vacuum log block 단위로 늦게 회수되어 OOS 페이지가 일시적으로 2배까지 늘어납니다.

**다음 단계**
1. CBRD-28550 (OOS 확장 크기 선확인) 수정
2. 그 이후 `_db_histogram` OOS 허용을 제품 코드로 정리(POC 토글 제거, 테스트 추가)
3. 측정 결과와 OOS 제외 판단 함수는 CBRD-28536 (카탈로그 `REC_BIGONE` 제거 방향)에서 재사용합니다.
