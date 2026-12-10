[~hikwon] CBRD-27827은 CTP TC를 추가하지 않습니다. 사유와 수정 검증 내용을 남깁니다.

**1. 왜 CTP TC로 판정할 수 없는가**

- 결함은 한 세션이 OOS 파일에 새 페이지를 할당하느라 파일 헤더를 쥔 짧은 순간에, 다른 세션이 후보 페이지의 소유를 확인해야 드러납니다. SQL로 이 순간을 맞출 수 없고, 이 순간을 고정할 기존 fault injection 지점도 없습니다. 파일 헤더를 쥔 채 멈추는 유일한 지점(`FI_TEST_FILE_MANAGER_REUSED_FTAB_PAGE_HOLD`)은 파일 헤더의 partial table이 비어 첫 partial table page를 재사용하는 할당(헤더가 담는 섹터를 넘는 큰 파일)에서만 걸리고 120초 고정이라 TC에 쓸 수 없습니다.
- 동시 INSERT 부하로 재현율을 직접 쟀습니다(수정 7줄만 되돌린 debug 빌드, 8세션이 6,000자 OOS 값을 행마다 INSERT).
  - 80 CPU 호스트: 8×300행 10회 중 9회 서버 종료(`file_is_vpid_in_file` assertion), 1회는 직전 회차 재시작과 겹친 측정 오류.
  - CI 파드와 같은 8 CPU로 제한(taskset): 같은 부하 10회 중 7회만 실패.
  - 8세션을 lock으로 묶었다가 동시에 출발시키는 shell TC 초안, 8 CPU: 10회 중 6회만 실패.
  - 수정 빌드는 모두 통과했습니다.
- 수정이 빠져도 통과하는 회차가 나오므로 회귀 판정에 쓸 수 없고, 재현율이 CPU 수와 장비 부하에 달려 있어 CI 파드와 VM 정기 회귀에서 결과가 달라집니다.

**2. 수정은 무엇으로 검증했는가**

- 엔진 CTest `test_oos_concurrent_insert`(8세션 × 1,500행 × 3라운드): 수정 빌드 debug 10회 통과. 수정을 되돌린 빌드에서 debug 서버 abort와 release INSERT 실패를 확인했습니다(PR https://github.com/CUBRID/cubrid/pull/8330).
- 이번 재측정에서도 수정 빌드는 같은 부하 10회와 TC 초안 실행을 모두 통과했고, 되돌린 빌드의 서버 core 10개가 모두 `file_is_vpid_in_file` ← `oos_stats_find_page_in_bestspace`에서 멈춘 것을 확인했습니다.

**3. 회귀 감시**

- 위 CTest는 엔진 저장소에서 OOS 단위 테스트(`-DUNIT_TEST_OOS=ON`)와 함께 돕니다. gha-ci는 ctest를 돌리지 않습니다.
