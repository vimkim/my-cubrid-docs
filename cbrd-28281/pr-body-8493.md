https://jira.cubrid.org/browse/CBRD-28281

## Purpose

- OOS 파일에서 값이 지워져 빈 페이지가 생기면, 다음 INSERT가 새 공간을 잡기 전에 그 페이지를 다시 써야 합니다(ADR-0009). 이 규칙은 #8434(CBRD-27925)로 충족했고, 이 PR은 그 재사용 경로의 비용을 줄입니다.
- AS-IS: 빈 페이지를 파일에서 해제(dealloc)한 뒤 `file_alloc`으로 같은 페이지를 다시 받습니다. 그때마다 system operation이 두 번 돌고, 다른 INSERT도 쓰는 OOS 헤더 페이지 래치를 그동안 잡고 있습니다.
- TO-BE: 빈 페이지를 해제하지 않고 그 자리에서 다시 씁니다. 해제는 `file_destroy`에서만 일어납니다.
- 2026-11-05 미팅에서 유지하기로 한 vacuum fast path를 없애는 결정은 CBRD-28281에서 ADR-0011로 채택했습니다.

## Implementation

- 성장(새 페이지가 필요한 INSERT)은 빈 페이지 집합에서 후보를 하나씩 꺼내 조건부 WRITE 래치로 잡습니다. 래치를 잡은 채로 `PAGE_OOS`인지, 이 파일의 페이지인지, 비었는지, 레코드가 들어갈 자리가 있는지 확인하고 그대로 씁니다(`oos_try_reuse_page`).
- 지워진 slot이 남아 자리가 모자라면 페이지를 새 OOS 페이지로 다시 초기화합니다. 이 로그는 redo 전용입니다(`RVPGBUF_NEW_PAGE`, vacuum의 dropped-file 페이지와 같은 방식). undo가 있으면 페이지가 타입 없이 할당된 채로 남기 때문입니다.
- vacuum fast path(배치 끝에서 빈 페이지 해제)와 그것에 필요한 emptied-page 목록 전달 코드를 지웁니다. `oos_delete`의 `emptied_vpids` 인자도 없어집니다.
- 지우기로 빈 페이지는 bestspace 캐시(전체 OOS 파일이 함께 쓰는 1,000칸)에 넣지 않고 빈 페이지 집합에만 넣습니다. 캐시는 반쯤 찬 페이지가 씁니다.
- 빈 페이지를 찾는 lap(파일 전체 순회)은 READ 래치로 비었다고 확인한 페이지를 빈 페이지 집합에 넘기고, 이번 성장에 쓸 한 페이지만 바로 가져갑니다. 집합이 가득 차면(4,096) 파일에 `unknown` 표시를 남겨 다음 성장이 다시 lap을 돌게 합니다. 이 수정 전에는 집합 overflow나 재시작 뒤 성장마다 파일 크기에 비례하는 lap이 growth lock 아래에서 되풀이되었습니다.
- 집합에서 후보를 고르는 검사(`oos_reclaim_check_emptied`)는 마지막으로 고른 페이지 다음부터 이어서 보고, 끝에 닿으면 처음으로 한 번만 돌아갑니다. 매번 처음부터 다시 훑던 O(B²) 스캔을 없앱니다.
- 설계 결정은 `cubrid-oos-context`의 ADR-0011(채택)에 적었습니다(결정 9·10이 위 두 항목). ADR-0009 결정 3과 ADR-0010 결정 3을 고칩니다. JIRA CBRD-28315에 동기화했습니다.

## Remarks

- develop을 병합했습니다(head `8f698e7746`). `test_oos_real_vacuum_server.cpp`에서 같은 테스트 hang을 다른 방식으로 고친 CBRD-28436과 충돌해, 두 곳 모두 develop의 `flush_log_through_last_record ()`를 택했습니다. 이 PR의 `1b0fe8d0e3`(로그 강제 flush)와 겹치는 부분은 develop 쪽 코드로 정리했습니다.
- 측정(CBRD-27872 churn, release 빌드, #8434 기준과 비교): sector 수는 2,000행 32, 6,000행 94로 같습니다. 반복 churn에서 파일이 첫 사이클보다 커지지 않습니다. 대량 UPDATE는 2,000행 129→111 ms, 6,000행 386→334 ms입니다. 단건·동시 INSERT는 차이가 없습니다.
- 로그 레코드는 INSERT 1,000건당 약 10.2K에서 6.2K로 줄어듭니다.
- lap 수정 효과(집합보다 빈 페이지가 많은 파일): 빈 페이지 12,000개에서 lap 7,904→2회, 24,000개에서 5회이며 INSERT당 시간은 파일 크기와 무관합니다. 단위 테스트 `SetOverflowLapsOncePerSetRefill`, `RestartWithMoreEmptyPagesThanTheSetLapsOncePerSetRefill`이 이를 고정합니다(이전 코드에서는 lap 18회로 실패).
- **vacuum drain 지연(`0.34 s → 2.4 s`) 원인 규명**: `er_log_vacuum` 분석 결과, fast path 제거 후 vacuum worker가 `file_dealloc` sysop WAL로 후속 31쪽 블록을 스스로 닫아주던 부수 효과가 사라져 idle filler가 단일 31쪽 블록을 닫아야 해서 생기는 현상입니다(`REPEAT('f', 1500)` filler는 LZ4 압축 기준 약 2.07쪽 전진). 대기·filler 없는 연속 churn 3종에서 무한 누적이나 vacuum backlog는 없었고, 섹터 수도 ADR-0010과 같거나 작았습니다(500행 16 vs 17, 1,000행 24 vs 24, 동시 4세션 47 vs 48, 2,000행 36 vs 33~37).
- **재초기화~INSERT 사이 crash 공백 해소**: 빈 OOS 페이지를 대상으로 하는 undo 경로가 코드상 0건임을 확인했고, `oos_test_exit_after_empty_page_reinit` 훅으로 `RVPGBUF_NEW_PAGE` flush 직후 `RVOOS_INSERT` 전 crash 테스트 2건(단독·선행 미커밋 `RVOOS_INSERT`로 active UNDO 동반)을 추가했습니다. HA/CDC 판독기가 이 redo 전용 재초기화에 기대는 불변식은 `oos_reinit_empty_page` 주석에 적었습니다.
- 테스트: Debug 빌드 `ctest -R oos` 74/74 통과(develop 병합 뒤). `OosRealVacuumUpdateNotify.*`를 ctest에 등록했습니다.
- TC: `tc/pr-8493`은 두 testcase 저장소 모두 develop과 차이가 없습니다(CUBRID/cubrid-testcases#4557, CUBRID/cubrid-testcases-private-ex#5257, 변경 파일 0).
- 자체 코드 리뷰: 확인된 결함 없음. 남은 참고 사항은 부하 상태에서 40 s filler 기한을 넘긴 crash 테스트 1건(재실행 통과, 원인 미확인)과, 재시작 뒤 첫 lap이 최대 4,096개 빈 페이지를 한 번의 성장에서 집합에 넘긴다는 점입니다(총 작업량은 같음). https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28281/code-review-pr8493.md
- 남은 점: 여러 OOS 파일이 동시에 churn하는 경우는 측정하지 않았습니다.
- 기술 검증 상세 보고서: https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28281/adr-0011-technical-verification.md
