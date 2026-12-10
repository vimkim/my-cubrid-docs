[~hikwon] CBRD-27858은 CTP TC를 추가하지 않습니다. 사유와 수정 검증 내용을 남깁니다.

**1. 왜 CTP TC로 판정할 수 없는가**

- 결함은 다음 네 가지가 이 순서로 겹쳐야 생깁니다. (1) DELETE된 행이 다른 페이지로 옮겨진(relocation) 상태이고 OOS 값을 가집니다. (2) vacuum이 옮겨진 자리(forward 슬롯)를 비우고 그 페이지의 latch를 놓습니다. (3) 그 직후 다른 트랜잭션이 그 페이지에 INSERT해 같은 슬롯을 받고 commit합니다. (4) vacuum의 내부 작업(sysop)이 끝나기 전에 OOS 삭제가 실패하거나 서버가 중단됩니다.
- 수정 전 코드에서 (2)와 (4) 사이는 OOS 값 하나를 지우는 짧은 구간이고, SQL로는 vacuum이 언제 그 행을 처리할지 정할 수 없습니다. 이슈 본문의 재현도 서버 코드에 재현 전용 계측(이 구간을 최대 120초로 늘리고 OOS 삭제 실패를 흉내 냄)을 넣어서 했습니다.
- develop에는 이 순서를 고정할 fault injection 지점이 없습니다(develop `76748341be`의 `fault_injection.h` 전체 확인). forward 슬롯을 비운 뒤 vacuum을 붙잡아 두는 지점도, vacuum의 OOS 삭제 준비를 실패시키는 지점도 없습니다. `FI_TEST_VACUUM_OOS_HEADER_WAIT_TIMEOUT`(800000)과 `FI_TEST_OOS_RECLAIM_HEAD_FIX_TIMEOUT`(1000000)은 각각 heap header 대기와 OOS chain head 고정을 실패시킬 뿐 (3)이 끼어들 시간을 만들지 않습니다. `FI_TEST_LOG_MANAGER_RANDOM_EXIT_*`(500000, 500001)은 임의 시점에 서버를 끝내므로 (3)과 겹치는 순서를 고정하지 못합니다. 새 FI 지점은 엔진 변경이라 TC 범위를 벗어납니다.
- 수정 후에는 vacuum이 sysop을 더 이상 취소할 수 없는 시점까지 forward 페이지를 잡고 있어 (3)이 끼어들 구간이 없습니다. TC를 만들어도 수정된 빌드에서는 통과하지만, 수정이 빠진 빌드에서 결정적으로 실패하게 만들 수 없어 회귀 판정에 쓸 수 없습니다.

**2. 수정은 무엇으로 검증했는가**

- 수정 PR [cubrid#8348](https://github.com/CUBRID/cubrid/pull/8348)(feature/oos-merge에 머지, OOS 머지 [cubrid#7990](https://github.com/CUBRID/cubrid/pull/7990)으로 develop에 반영). 이슈 본문의 재현 계측으로 수정 전후를 비교했습니다.
  - 수정 전: debug는 `spage_insert_for_recovery` assertion으로 종료하고 재시작 복구도 같은 assertion에서 실패했습니다. release는 페이지의 레코드 수가 어긋나 `spage_compact` FATAL로 종료했습니다.
  - 수정 후: debug·release에서 OOS 삭제 실패 주입과 서버 강제 종료를 각각 실행했습니다. INSERT는 forward 페이지를 기다린 뒤 진행했고, commit된 행이 인덱스와 heap에서 모두 조회됐으며, `checkdb`가 통과했습니다.
- TLA+ 모델 검증: vacuum 작업자 1개, 동시 INSERT 2개, 각 실패 지점의 실패, 서버 중단 최대 2회의 모든 실행 순서를 TLC 모델 검사기로 탐색했습니다. 수정 전 코드(`dcbf09e4f7`)에서는 "취소 처리가 되돌릴 forward 슬롯이 비어 있다"는 속성이 깨지는 반례(이 이슈의 순서)가 나왔고, 수정 커밋(`628857607`)에서는 같은 속성이 통과했습니다(5,502 상태). 2026-12-11에 다시 실행해 같은 결과를 확인했습니다. [결과 요약](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27858/tla-recheck-20261211.md)
- develop은 이후 [CBRD-28022](https://jira.cubrid.org/browse/CBRD-28022)에서 OOS 회수를 sysop commit의 postpone으로 옮기며, 페이지를 놓는 시점을 `LOG_SYSOP_START_POSTPONE` 기록 뒤로 바꿨습니다. 이 기록 뒤에는 sysop이 취소되지 않으므로 같은 보장이 유지됩니다. 모델은 수정 커밋 기준이고, 이 구조 변경은 단위 테스트 `OosServerVacuumCrashRecovery.CrashAfterAnInsertReusedTheSlotDuringTheReclaimKeepsTheRowAndEndsTheReclaim`(`unit_tests/oos/test_oos_server_crash_recovery.cpp`)이 다룹니다. vacuum이 놓은 슬롯에 다른 트랜잭션이 INSERT를 commit한 뒤 서버를 중단하고, 재시작 복구가 그 행을 덮어쓰지 않고 OOS 회수를 끝내는지 확인합니다.

**3. 회귀 감시**

- 위 단위 테스트는 엔진 저장소에 남아 있어 OOS 단위 테스트(`-DUNIT_TEST_OOS=ON`) 실행 시 함께 돕니다. gha-ci는 ctest를 돌리지 않으므로 CI 회귀 감시는 아닙니다.
