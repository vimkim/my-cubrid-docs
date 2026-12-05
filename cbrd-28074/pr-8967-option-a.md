# PR #8967 Option A: 사소한 지적 3건과 Greptile 스레드 1건 처리

- PR: [CUBRID/cubrid#8967](https://github.com/CUBRID/cubrid/pull/8967), head `6fee3dfbf6f5f1e11642e4d9309a34fbde35b765` (변경 없음)
- 근거 보고서: [pr-8967-review.md](pr-8967-review.md) (N-1, N-2, N-3), Greptile 스레드 [r4799980576](https://github.com/CUBRID/cubrid/pull/8967#discussion_r4799980576)
- 처리일: 2026-12-05 (사용자 승인 Option A)
- 결론: 코드와 테스트를 바꾸지 않았습니다. 세 지적 모두 이 PR의 범위 밖이거나 이 PR에서는 나아지지 않습니다.

## 지적별 판단

| ID | 지적 | 판단 | 근거 |
|---|---|---|---|
| N-1 = Greptile P2 | bitmap index scan에서는 보정 후에도 `oos time` 이 index 줄의 `time` (`elapsed_scan - bitmap_heap_time`) 보다 클 수 있다 | 후속 이슈로 넘김 | 이 PR 전부터 있던 동작이고, serial (`scan_manager.c:5668`, `5768`)과 병렬 (`px_scan_task.cpp:585-590`) 모두 같습니다. 상한을 index 줄의 `time` 으로 낮추면 heap 단계의 실제 OOS 시간을 줄여서 표시하게 됩니다. 올바르게 고치려면 heap 단계의 OOS 시간을 `bitmap heap lookup` 줄로 옮겨야 하고, 이 과정에서 trace 출력 형식이 바뀝니다. CBRD-28074 는 row-by-row 병렬 heap scan만 다룹니다. |
| N-2 | unit test는 helper만 확인하고, 두 호출 위치는 자동 테스트가 없다 | 바꾸지 않음 | CTP는 trace 숫자를 `?` 로 가리고, 테스트 규칙상 기능 TC에서 시간을 확인하지 않습니다. 호출 위치를 unit test로 확인하려면 병렬 scan의 server 코드를 테스트에 링크해야 해서 범위가 커집니다. 호출 위치는 [analysis.md](analysis.md) 의 수정 전후 수동 재현으로 확인했습니다. |
| N-3 | `UNIT_TEST_OOS=ON` 에서 `test_oos_vacuum_server.cpp`, `test_oos_real_vacuum_server.cpp` 가 `heap_alloc_new_pages ()` 를 인자가 부족한 채로 호출해 컴파일되지 않는다 | 이 PR에서 고치지 않음 | develop 의 기존 문제입니다 (CBRD-27761, #8251 이후). 이 PR 과 관계가 없고, 2026-12-05 의 `origin/develop` 에도 아직 고쳐지지 않았습니다. 별도 이슈를 등록할지는 사용자가 정합니다. |

## 수행한 작업

- Greptile 스레드 답글: [r4808808147](https://github.com/CUBRID/cubrid/pull/8967#discussion_r4808808147). 스레드는 resolve 하지 않았습니다.
- `@greptileai review this` 1회 게시: [issuecomment-7431185833](https://github.com/CUBRID/cubrid/pull/8967#issuecomment-7431185833)
- `cubrid-pr-flow minor-resolved --pr 8967 --json`: `already_processed`, review_state `passed_with_minors`
- 코드 커밋이 없으므로 다시 빌드하거나 ctest 를 실행하지 않았고, 새로 push 하지도 않았습니다.
