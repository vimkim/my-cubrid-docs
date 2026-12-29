https://jira.cubrid.org/browse/CBRD-28863

## Purpose

- vacuum은 삭제된 행을 나중에 정리하는 기능입니다. 정리할 로그 구간(log block)을 1024개짜리 버퍼로 전달받습니다. vacuum이 밀려 이 버퍼가 가득 차도 block을 잃지 않게 합니다.
- AS-IS: 넘친 block을 버립니다. release 서버는 계속 돌지만, 뒤 block이 처리되면 버린 block은 재시작해도 정리되지 않고 `checkdb`가 실패합니다. debug 서버는 `assert`로 멈춥니다.
- TO-BE: 넘친 block을 메모리에 보관했다가 순서대로 처리합니다. 보관할 메모리도 없으면 다음 재시작 때 로그에서 다시 찾습니다.

## Implementation

- `src/query/vacuum_block_data_queue.hpp`(신규): 기존 lock-free 버퍼 뒤에 넘침 목록을 붙였습니다. 목록이 빌 때까지 버퍼를 쓰지 않아 순서가 유지됩니다.
- `vacuum_produce_log_block_data ()`: 저장에 성공한 뒤에만 로그 헤더의 block 정보를 지웁니다. 목록 할당에 실패하면 서버를 멈추지 않고, 재시작할 때까지 새 block을 받지 않습니다(인계 중지).
- 알림: 에러 코드 `ER_VACUUM_BLOCK_BUFFER_OVERFLOW`(-1472)와 `ER_VACUUM_BLOCK_HANDOFF_STOPPED`(-1473)를 추가했습니다. 인계 중지는 10분마다 서버 에러 로그에 남고 `vacuumdb --dump`에도 나옵니다.
- `src/transaction/log_append.cpp`: 인계 중지 상태에서는 맞지 않는 debug `assert` 조건을 완화했습니다.

## Remarks

- 리뷰할 부분: 로그를 쓰는 쪽은 `prior_lsa_mutex`를 잡고 있어 vacuum을 기다릴 수 없습니다. 락 순서는 `prior_lsa_mutex` → 넘침 목록 mutex입니다.
- 인계 중지의 대가: 재시작할 때까지 새 block의 vacuum이 멈추고 보관 로그가 쌓입니다. 그 재시작 때 TDE 키 파일이 없으면 받지 않은 block을 영구히 잃습니다. 기존 복구 코드의 한계이며, 알림 메시지에 키 파일이 필요하다고 적었습니다.
- 이 PR로 해결되지 않는 결함: 디스크가 가득 차 vacuum data에 새 페이지를 할당하지 못하면, 버퍼에서 이미 꺼낸 block을 잃습니다. 이전부터 있던 결함이며 [CBRD-29320](https://jira.cubrid.org/browse/CBRD-29320)에서 다룹니다.
- 디스크와 로그 형식은 바뀌지 않습니다. 이미 잃은 block은 되살리지 않습니다. TC 저장소 변경은 없습니다.

### Test Plan

현재 커밋 `6475cdea52`의 결과입니다.

- debug 전체 `ctest`(로컬): 118개가 모두 통과했습니다.
  - 추가한 `ctest` 4개가 포함됩니다. 할당 실패를 주입한 뒤 정상 종료하거나 비정상 종료하고 재시작해도 삭제한 행이 모두 정리됩니다.
  - `test_oos_update_reuse_rollback`(시험의 경합으로 추정): 이번에는 통과했지만, 직전 커밋 `5d571e3f13`에서는 한 번 실패했습니다. 그때 DB를 새로 만들어 따로 4번 다시 돌리면 모두 통과했습니다. 실패한 비교에서는 행 헤더의 insert MVCCID(행을 넣은 트랜잭션 번호)만 빠져 있어, 행을 두 번 읽는 사이에 vacuum이 지운 것으로 보입니다. 이 변경이 없는 PR 8956의 빌드에서도 [같은 비교가 실패한 기록](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28614/code-review-pr8956-d9ceb9b/evidence/ctest-update-reuse-verbose-failure.txt)이 있습니다.
- CI: `develop` `a48d55a0a3`과 합친 빌드에서 shell, SQL, medium, CCI SQL이 [모두 통과](https://github.com/CUBRID/cubrid/actions/runs/52489829285)했습니다. 이 결과는 [전체 실행](https://github.com/CUBRID/cubrid/actions/runs/52469860121)에서 실패한 shell 시험 `cbrd_28634` 하나만 다시 돌려 얻었습니다. 현재 커밋에서 한 번씩 실패한 시험은 두 개이며, 둘 다 다른 PR에서도 같은 증상으로 실패합니다.
  - `cbrd_28634`: 해시 조인을 반복한 뒤 메모리가 1,179,840바이트 늘어 시험의 한도 1,000,000바이트를 넘었습니다. 조회 결과는 맞았습니다. 이 PR이 없는 [`develop` 실행](https://github.com/CUBRID/cubrid/actions/runs/52325377805)에서도 같은 실패가 있습니다.
  - `cbrd_28971`: [그 전 전체 실행](https://github.com/CUBRID/cubrid/actions/runs/52455353364)에서 실패했고 다음 전체 실행에서는 통과했습니다. 재시작할 때 로그에 없는 페이지 31을 읽다 서버가 멈추는 결함이며, [CBRD-29318](https://jira.cubrid.org/browse/CBRD-29318)과 증상이 같습니다. 실패한 함수 `vacuum_collect_dropped_files_in_log`는 이 PR이 바꾸지 않았습니다.

아래는 이전 커밋의 로컬 결과이며 현재 커밋에서 다시 실행하지 않았습니다. 그 뒤 이 PR에서는 메시지, 오류 코드, 주석, 테스트만 바꿨고 `develop`을 병합했습니다.

- release 재현(50만 행 삭제, vacuum 주기 12초): 남은 행이 178,265개에서 0개가 됐고 `checkdb`가 정상입니다.
- block을 버리던 동작으로 되돌리면 추가한 서버 테스트 3개가 실패합니다.
- TDE 키 파일 없이 한 번 재시작하는 경우는 [자체 리뷰](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28863/code-review.md)에서 실행했습니다. 48행 중 25행이 키를 되돌린 뒤에도 정리되지 않았습니다.

실행하지 않은 검증: 실제 메모리 부족 상황입니다. 오류 주입으로만 확인했습니다.

<!-- no-auto-merge -->
