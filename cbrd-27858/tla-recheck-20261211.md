# CBRD-27858 TLA+ 모델 재검증 (2026-12-11)

CBRD-28817(guava OOS TC 공백 보강)에서 CBRD-27858의 "TC 불필요" 사유 근거로 vacuum slot-undo 모델을 다시 실행한 결과다. 모델은 vacuum 작업자 1개가 행 하나를 지우는 동안 INSERT 트랜잭션 2개, 각 실패 지점의 실패, 서버 중단 또는 fail-stop 최대 2회의 모든 순서를 TLC 1.7.4로 탐색한다.

| 소스 | 의미 | ForwardSlotUndoFindsEmptySlot | 그 밖의 속성 |
|---|---|---|---|
| `dcbf09e4f7` | 이슈 분석 기준(PR 7990, 수정 전) | 실패: CBRD-27858 반례 (396 상태) | Home 통과, OOS chunk는 CBRD-27781 known finding, reclaim 두 속성 통과 |
| `628857607` | 수정 PR 8348 | 통과 (5,502 상태). 수정 후 코드는 반례가 요구하는 `fwd_release=before_oos_delete` 모양이 아니다 | Home 통과, OOS chunk는 CBRD-27781 known finding, reclaim 두 속성 통과 |
| `76748341be` | 현재 develop | 실행 안 됨: `OUT OF SYNC` (CBRD-28022로 OOS 회수가 sysop commit의 postpone으로 바뀌어 모델의 가정과 다름) | 해당 없음 |

`628857607`의 종료 코드 3은 모델 동기화 이후 대상 함수가 바뀌었다는 뜻이며, 바뀐 것은 수정이 옮긴 forward 페이지 해제 지점이다. 스크립트가 그 지점을 코드에서 직접 읽으므로 모델은 이 코드를 설명한다.

현재 develop의 구조는 모델 대신 단위 테스트 `OosServerVacuumCrashRecovery.CrashAfterAnInsertReusedTheSlotDuringTheReclaimKeepsTheRowAndEndsTheReclaim`이 다룬다.

## 수정 커밋 출력

```text
source: commit 628857607
  fwd_release                            after_sysop_end    released at src/query/vacuum.c:2576
  fwd_release_on_abort                   after_abort        held through log_sysop_abort; the caller releases it
  oos_delete                             in_sysop_undoable  called at src/query/vacuum.c:2564
  reclaim_order                          head_first         read at src/storage/oos_file.cpp:3278; unused under oos_delete=in_sysop_undoable
  link_stamp                             false              no link stamp is compared; unused under oos_delete=in_sysop_undoable
  HomeSlotUndoFindsEmptySlot       PASS  [5502 distinct states]
  ForwardSlotUndoFindsEmptySlot    PASS (known finding CBRD-27858 needs fwd_release=before_oos_delete; this code has another shape)  [5502 distinct states]
  OosChunkUndoFindsEmptySlot       KNOWN FINDING CBRD-27781  [422 distinct states]
       5. vacuum: oos_delete_chain fixes the OOS page of chunk 1
       6. vacuum: oos_delete_chain logs RVOOS_DELETE and calls spage_delete on the OOS page of chunk 1; the page latch is released
       7. vacuum: oos_delete fails before it changes the OOS page of chunk 2, so vacuum_heap_record calls log_sysop_abort
  OosReclaimDeletesOnlyItsChain    PASS  [5502 distinct states]
  OosReclaimFinishesChain          PASS  [5502 distinct states]
```

## 수정 전 출력

```text
source: commit dcbf09e4f7fd02ff9c8fc6493ec8887fc2919d67
  fwd_release                            before_oos_delete  released at src/query/vacuum.c:2557
  fwd_release_on_abort                   before_abort       released at src/query/vacuum.c:2557
  oos_delete                             in_sysop_undoable  called at src/query/vacuum.c:2563
  reclaim_order                          head_first         read at src/storage/oos_file.cpp:3278; unused under oos_delete=in_sysop_undoable
  link_stamp                             false              no link stamp is compared; unused under oos_delete=in_sysop_undoable
  HomeSlotUndoFindsEmptySlot       PASS  [14834 distinct states]
  ForwardSlotUndoFindsEmptySlot    KNOWN FINDING CBRD-27858  [396 distinct states]
  OosChunkUndoFindsEmptySlot       KNOWN FINDING CBRD-27781  [774 distinct states]
       5. vacuum: oos_delete_chain fixes the OOS page of chunk 1
       6. vacuum: oos_delete_chain logs RVOOS_DELETE and calls spage_delete on the OOS page of chunk 1; the page latch is released
       7. vacuum: oos_delete fails before it changes the OOS page of chunk 2, so vacuum_heap_record calls log_sysop_abort
  OosReclaimDeletesOnlyItsChain    PASS  [14834 distinct states]
  OosReclaimFinishesChain          PASS  [14834 distinct states]
```

## 수정 전 반례 (ForwardSlotUndoFindsEmptySlot)

```text
  ForwardSlotUndoFindsEmptySlot    KNOWN FINDING CBRD-27858  [396 distinct states]
       1. vacuum_heap_page fixed the pages and calls vacuum_heap_record
       2. vacuum: log_sysop_start
       3. vacuum: spage_vacuum_slot on the home page and its undo log
       4. vacuum: spage_vacuum_slot on the forward page, heap_add_bestpage, and its undo log; the forward page latch is released
       5. vacuum: heap_recdes_get_oos_refs fails, so vacuum_heap_record calls log_sysop_abort
       6. INSERT t1: fixes the forward page, which has a free slot
       7. INSERT t1: spage_find_free_slot hands out the freed slot on the forward page
       8. INSERT t1: releases the forward page
       9. vacuum: log_sysop_abort undoes the removal on the forward page (spage_insert_for_recovery)
```

재실행: `python3 <cubrid-verify-vacuum-slot-undo>/scripts/check.py --rev <commit>` (TLA+ tools 1.7.4).
