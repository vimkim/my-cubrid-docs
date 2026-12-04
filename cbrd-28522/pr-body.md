https://jira.cubrid.org/browse/CBRD-28522

## Purpose

- OOS 단위 시험은 실행 파일 하나에 여러 시험을 두고, ctest 항목마다 `--gtest_filter` 로 실행할 시험을 고릅니다. 어떤 필터에도 없는 시험은 ctest를 전부 돌려도 실행되지 않습니다.
- AS-IS: `test_oos_real_vacuum_server` 의 vacuum 알림(`RVOOS_NOTIFY_VACUUM`) 시험 5개가 `unit_tests/oos/CMakeLists.txt` 의 어떤 필터에도 없습니다. `test_oos_workspace_loader` 필터에는 없는 시험 이름(`LoaderRejectsOosBigoneButKeepsOrdinaryBigone`)이 남아 있어서, 이름이 바뀐 `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` 도 실행되지 않습니다. 이 시험들이 지키는 동작이 깨져도 ctest는 통과합니다.
- TO-BE: 5개 시험이 새 ctest 항목 2개로, loader 시험이 기존 항목에서 실행됩니다.

## Implementation

- `test_oos_real_vacuum_notify`: `OosRealVacuum.NotifyOlderThanBlockOldestKeepsBlockOrderAndDrains`, `OosRealVacuum.NotificationOnlyBlockIsProducedAndVacuumed`. 같은 fixture의 `test_oos_real_vacuum_rows`·`_snapshots` 와 같은 속성(`OOS_DB`, `RUN_SERIAL`, `TIMEOUT 60`)을 씁니다.
- `test_oos_real_vacuum_latch_timeout_notify`: `OosRealVacuumHeaderHeld` 의 UPDATE 알림 deferral 시험 3개(`UpdateNotificationDeferredWhileHeaderHeldThenReclaimed`, `UpdateNotificationDeferralLeavesRestOfBlockToVacuum`, `FailingHeapNotificationsCostOneLookupPerRun`). 다른 latch timeout 항목처럼 `OOS_HEADER_HELD_ENV`(page latch timeout 2000ms, fault injection 800000, vacuum worker 1개)에서 돕니다.
- `test_oos_workspace_loader` 필터의 옛 시험 이름을 현재 이름 `OosWorkspaceTest.LoaderRejectsEveryBigoneUserRecord` 로 바꿉니다.
- 시험 코드와 엔진 코드는 바꾸지 않습니다.

## Remarks

- 의존성: 현재 develop에서는 `-DUNIT_TEST_OOS=ON` 빌드가 `test_oos_real_vacuum_server.cpp` 와 `test_oos_vacuum_server.cpp` 의 컴파일 오류(`heap_alloc_new_pages` 인자 수)로 실패합니다. #8895(CBRD-28605)가 이를 고치므로, 이 PR은 그 수정을 다시 넣지 않았습니다. 로컬에서 ctest로 확인하려면 #8895가 먼저 필요합니다. gha-ci는 unit test를 빌드하지 않으므로 CI에는 영향이 없습니다.
- 같은 파일의 `OosRealVacuumUpdateNotify.*` 3개는 #8493(CBRD-28281)이 `test_oos_real_vacuum_update_notify` 로 등록하므로 여기서 뺐습니다. 두 PR은 `CMakeLists.txt` 의 같은 위치를 고치므로, 나중에 병합되는 쪽에서 rebase 충돌을 풀어야 합니다.
- 검증(debug 빌드, `-DUNIT_TEST_OOS=ON`, #8895를 임시로 적용): `ctest -R test_oos_real_vacuum` 10개(fixture 2개 포함)가 모두 통과했습니다. 새 항목은 10.0초와 12.7초 걸렸고, 시험 하나는 1.3–4.2초입니다. 새 항목 2개를 `--repeat until-fail:5` 로 다시 돌려 25번 모두 통과했습니다. `ctest -R test_oos_workspace` 6개도 모두 통과했습니다. loader 항목은 21.2–21.8초(4번 실행)이고, 되살린 시험은 약 8.9초입니다.
- `unit_tests/oos` 와 `unit_tests/oos/sql` 의 모든 필터 항목을 시험 목록과 비교했습니다. 이 PR 뒤에 필터에 없는 시험은 #8493이 등록하는 3개뿐이고, 없는 시험 이름을 가리키는 필터는 없습니다.
