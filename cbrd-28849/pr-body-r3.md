https://jira.cubrid.org/browse/CBRD-28849

## Purpose

- 볼륨을 추가하면 이전 볼륨의 헤더에 새 볼륨을 가리키는 링크를 쓰고, `boot_Db_parm`에 볼륨 수를 적습니다. 재기동은 링크로 찾은 볼륨이 이 수보다 적으면 DB를 열지 않습니다. 그래서 링크가 먼저 디스크에 확정(fsync)되어야 합니다.
- AS-IS: 이전 볼륨을 fsync하는 단계가 없습니다. DWB(double write buffer)를 끄면 `addvoldb`가, DWB 설정과 상관없이 볼륨 추가의 되돌리기가 순서를 어깁니다. 이때 전원이 나가면 재기동이 거부될 수 있습니다.
- TO-BE: 볼륨 추가와 그 되돌리기가 재기동에 필요한 순서로 디스크에 확정됩니다.

## Implementation

- `disk_format`: 새 볼륨의 링크를 쓴 이전 볼륨도 fsync합니다.
- `disk_set_link`: 다른 스레드가 이전 볼륨의 헤더를 쓰는 중이어도 새 링크가 써질 때까지 기다리는 `pgbuf_flush_and_wait`는 [#8961](https://github.com/CUBRID/cubrid/pull/8961)로 develop에 들어갔습니다. 이 PR은 쓰기가 실패했을 때 `ER_FAILED` 대신 실제 I/O 오류를 돌려주도록 바꿉니다.
- `pgbuf_rv_flush_page`: 임시 용도가 아닌 볼륨도 페이지를 쓴 뒤 fsync합니다. 볼륨 추가를 되돌릴 때 링크가 확정되기 전에 볼륨 파일이 지워지지 않습니다.
- `fileio_format`: **DWB가 켜져 있으면 새 영구 볼륨의 초기화 페이지를 DWB 없이 직접 씁니다. 서버 모드의 볼륨 추가에도 적용됩니다.** 16MB마다, 그리고 끝에 fsync합니다. 그러지 않으면 [#9287](https://github.com/CUBRID/cubrid/pull/9287)부터 SA 모드의 DWB가 1MB마다 fsync해서 `addvoldb -S`가 2.8배 느려지기 때문입니다.
- 새 볼륨의 fsync가 실패하면 "공간 부족" 대신 실제 오류(`ER_IO_SYNC`)를 알립니다. `disk_reserve_sectors`도 이 오류를 다른 I/O 오류처럼 처리합니다.
- debug 빌드용 fault injection 100006(볼륨 추가를 커밋하기 전에 종료)을 추가했습니다.

## Remarks

- 새 볼륨이 DWB를 거치지 않아도 되는 이유: 초기화가 끝나고 fsync되기 전에는 아무것도 새 볼륨을 가리키지 않습니다. 그 전에 죽으면 복구가 볼륨을 지우거나 다시 포맷합니다.
- 성능(release 빌드, DWB on). 수정 전은 #9287이 병합되기 전의 develop이고, #8961과 #9287을 합친 뒤에는 다시 재지 않았습니다.

| 작업 | 수정 전 | 수정 후 |
|---|---|---|
| `createdb` 512MB | 2.41초 | 1.66초 |
| `addvoldb -S` 512MB | 1.73초 | 0.86초 |
| 서버 `addvoldb -C` 1GB | 약 11초 | 약 1.4초 |

- 서버에서 1GB 볼륨을 추가하는 동안 다른 세션의 최대 커밋 지연은 12ms → 15ms입니다. 끝에 한 번만 fsync하면 최대 280ms까지 늘어서 16MB로 나눴습니다.
- 테스트: I/O 순서를 기록하는 shell TC `cbrd_28849`를 추가합니다. debug 빌드에서 #9287만 있으면 10개 항목 중 6개가 실패하고, 이 PR까지 있으면 모두 통과합니다. `addvoldb -S` 강제 종료 30회와 백업 뒤 추가한 볼륨의 복원에서도 데이터가 온전했습니다.
- 이전 볼륨 헤더의 쓰기를 붙잡아 둔 채 `addvoldb -C`를 실행했습니다(debug, DWB off). `pgbuf_flush_and_wait`가 없으면 2회 모두 링크가 fsync되지 않은 채 첫 볼륨을 썼고, 있으면 2회 모두 링크가 먼저 fsync됐습니다. DWB on과 되돌리기 경로에서는 이 상황을 만들지 못했습니다. TC는 쓰기의 내용이 아니라 순서를 기록하므로 이 경우를 검사하지 못합니다.
- 확인하지 못한 것
  - 실제 전원 차단은 시험하지 않았습니다. 재기동 거부는 fsync되지 않은 파일을 이전 내용으로 되돌려 재현했습니다.
  - 지워진 볼륨과 같은 번호로 새 볼륨을 만들 때, DWB에 남은 옛 페이지가 새 볼륨을 덮어쓰지 않도록 먼저 DWB를 비웁니다. 이 부분은 코드로만 확인했습니다.
- 리뷰할 부분: `fileio_format`의 DWB 우회와 복구 경로. DWB를 껐을 때 새 볼륨이 링크보다 늦게 fsync되는 기존 동작은 바꾸지 않았습니다.
- 한계: 되돌리는 중에 링크의 쓰기나 fsync가 실패하면 #8961처럼 오류를 로그에만 남기고, 볼륨 파일은 그대로 지웁니다. 되돌리기는 이 오류를 받아도 멈추지 않고, debug 빌드에서는 assert로 중단되기 때문입니다. 오류를 주입해 보니 원래 I/O 오류가 표시되고 볼륨 추가가 되돌려졌으며, DB도 다시 열렸습니다. 다만 이런 실패 뒤에 전원까지 나가면 재기동이 거부될 수 있습니다.
- #8961과 #9287이 들어간 develop을 합친 뒤 다시 확인했습니다. 새 TC는 debug 10개, release 6개 항목이 모두 통과합니다. DWB가 켜져 있고 이전 볼륨이 임시 용도(`addvoldb -p temp`)일 때도 링크가 먼저 fsync됩니다.

🤖 Generated with [Claude Code](https://claude.com/claude-code)
