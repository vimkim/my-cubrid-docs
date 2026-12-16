# CBRD-27323 원인 분석: 11.4 debug 서버가 heap header latch 대기 시간 초과로 멈춤

- 분석일: 2026-12-15 ~ 2026-12-16 (Asia/Seoul)
- 관련 이슈: [CBRD-27323](http://jira.cubrid.org/browse/CBRD-27323), [CBRD-26325](http://jira.cubrid.org/browse/CBRD-26325) (develop, 같은 증상), [CBRD-27739](http://jira.cubrid.org/browse/CBRD-27739) (주인 없는 latch), [CBRD-28191](http://jira.cubrid.org/browse/CBRD-28191), [CBRD-26176](http://jira.cubrid.org/browse/CBRD-26176), [CBRD-27356](http://jira.cubrid.org/browse/CBRD-27356)
- 기준 소스
  - 크래시 빌드: 11.4.6.1953-c447ed0 = `CUBRID/cubrid` [`c447ed0c96a7c96000a5dc3076fdf557b926fdbf`](https://github.com/CUBRID/cubrid/tree/c447ed0c96a7c96000a5dc3076fdf557b926fdbf)
  - 재현 빌드: `origin/release/11.4` [`1e7b71d8ad387aec6b1d82526375268154765157`](https://github.com/CUBRID/cubrid/tree/1e7b71d8ad387aec6b1d82526375268154765157), debug_gcc preset, 소스 수정 없음
  - 비교 대상 develop: [`ee957d8b6339d2fa2a641a089f873ec35f04a62e`](https://github.com/CUBRID/cubrid/tree/ee957d8b6339d2fa2a641a089f873ec35f04a62e)
- 독자: CBRD-27323 담당자와 리뷰어, CBRD-27739/28191 11.4 backport 담당자, QA(cbrd_25350 TC)

## 질문과 결론

질문: 11.4.6 debug 서버가 `pgbuf_timed_sleep ()` 의 `assert (0)` 에서 멈춘 원인은 무엇인가? CBRD-26325, CBRD-27739 와 원인이 같은가? 수정은 어느 브랜치에서 해야 하는가?

결론:

1. **원인은 heap header 페이지 한 장에서 INSERT 가 모두 직렬화되는 구조다 (convoy).** 11.4 의 INSERT 는 heap header 를 WRITE 로 잡은 채 새 페이지 할당과 볼륨 확장/추가까지 진행한다. 대기열 길이와 보유 시간의 곱이 `page_latch_timeout_in_msecs`(300초)를 넘으면, debug 빌드는 임시로 남아 있던 `assert (0)` 에서 멈춘다. release 빌드에서는 해당 트랜잭션만 철회된다.
2. **CBRD-26325 와 원인이 같다.** 함수, 스택, TC 계열(`cbrd_25350_*`)이 모두 같다.
3. **CBRD-27739 의 주인 없는 latch 는 이 재현의 원인이 아니다.** 같은 서명을 만들 수 있는 별개 결함이고, 11.4 에도 원인 A 가 남아 있다.
4. **develop 은 CBRD-26176 (#7353, bestspace 재설계)으로 이 경로가 없다.** 재설계는 11.4 패치로 backport 하기에 맞지 않다. 그래서 수정 대상은 release/11.4 에만 있고, 권장은 엔진을 수정하지 않는 것이다 (아래 [결정](#결정과-후속)).

확인하지 못한 것: QA 원본 코어(192.168.2.145)에 접근하지 못해 QA 에서의 보유자 스레드는 직접 보지 못했다. 기본값 300초는 로컬에서 재현되지 않았다.

## 크래시 지점

`c447ed0` 의 [`pgbuf_timed_sleep ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/page_buffer.c#L6599) 은 latch 대기를 `thread_suspend_timeout_wakeup_and_unlock_entry ()` 로 수행한다. 시간 초과(`r == ER_CSS_PTHREAD_COND_TIMEDOUT`, -1123)로 깨어나면 요청을 포기하고 `er_set_return:` 으로 간다. 트랜잭션의 대기 값이 무한(`old_wait_msecs == LK_INFINITE_WAIT`)이면 [page_buffer.c:6711-6712](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/page_buffer.c#L6711-L6712) 의 다음 코드에 걸린다.

```c
      /* FIXME: remove it. temporarily added for debugging */
      assert (0);
```

JIRA 코어의 frame 8 값: `r = -1123`, `wait_msecs = 300000`, `old_wait_msecs = -1`, `save_request_latch_mode = 2`(WRITE). 즉 300초 동안 WRITE latch 를 기다리다 시간 초과가 났다. 이 assert 는 develop 에도 그대로 있다 (`ee957d8b63` page_buffer.c:8197). 이 assert 를 어떻게 할지는 CBRD-27356(Open)의 정책 문제다.

호출 경로: `qexec_execute_insert → locator_insert_force → heap_insert_logical → heap_get_insert_location_with_lock → heap_stats_find_best_page (heap_file.c:3546) → pgbuf_ordered_fix (header, WRITE) → pgbuf_latch_bcb_upon_fix → pgbuf_block_bcb → pgbuf_timed_sleep`.

## 메커니즘 (11.4)

### heap header 를 잡은 채 할당과 볼륨 확장까지 진행

[`heap_stats_find_best_page ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/heap_file.c#L3506) 는 header 통계를 갱신하려고 heap header 페이지를 WRITE 로 fix 한다 (3546줄). 주석은 "header 를 exclusive 로 잡으면 heap 의 나머지도 잠긴 것으로 본다"고 설명한다. 이 래치를 쥔 채 다음 작업을 차례로 수행한다.

1. `heap_stats_find_page_in_bestspace ()`: best page 후보를 `LK_FORCE_ZERO_WAIT` 로 조건부 fix 하며 찾는다.
2. 없으면 `heap_stats_sync_bestspace ()`: 최대 2회 재시도하며 heap 일부를 훑는다.
3. 그래도 없으면 [`heap_vpid_alloc ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/heap_file.c#L4273) → [`file_alloc ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/file_manager.c#L5287): heap 파일 header 를 WRITE 로 fix 한다. 파일에 빈 섹터가 없으면 [`file_perm_expand ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/storage/file_manager.c#L4526) → `disk_reserve_sectors () → disk_extend () → disk_add_volume () → fileio_format ()/fileio_create ()` 로 볼륨을 늘리거나 새로 만든다. 디스크 I/O 를 하는 이 구간 내내 **heap header 와 파일 header 두 래치를 모두 쥐고 있다.**

같은 테이블에 INSERT 하는 모든 스레드는 heap header WRITE 를 받아야 하므로 FIFO 로 줄을 선다. 파일 header 는 `heap_scancache_start_internal ()` 의 `file_get_type ()` 이 READ 로 읽으므로, 이 경로를 지나는 INSERT 도 파일 header 에서 막힌다.

### 왜 300초에 이르는가

latch 대기에는 deadlock 감지가 없고 시간 초과로만 풀린다. 대기자 한 명의 대기 시간은 대기열에서 자기 앞에 선 보유자들의 보유 시간을 모두 더한 값이다.

TC `shell_perf/_06_issues/_25_1h/cbrd_25350/cbrd_25350_log` (private-ex) 의 시나리오 2(5회 반복)와 3 은 이 합을 키우는 조건을 모두 갖췄다.

- `max_clients=4000` 에서 `csql -c "insert into ttbl values ('a')"` 를 20000개 백그라운드로 실행한다. 코어 당시 접속 수는 1001 이었다.
- 테이블은 `ttbl(c char(2048))` 하나다. utf8 에서 한 행이 8212 바이트(코어의 `needed_space=8212`)라 16 KB 페이지에 2행만 들어간다. 따라서 약 2건마다 페이지를 할당한다.
- 매 반복마다 `--db-volume-size=20m` 으로 DB 를 새로 만든다 (11.4 는 64 MB 로 올려 잡는다). 그래서 볼륨 확장과 추가가 반복된다.

### develop 과의 차이

develop 은 [CBRD-26176 #7353](https://github.com/CUBRID/cubrid/pull/7353) (merge `e84a7f6dcd175e6ce85ceddb9a16036170cbe405`, 2026-07-22) 에서 메모리 기반 sharded bestspace 로 다시 설계했고, `heap_stats_find_best_page ()` 는 `ee957d8b63` 에 없다. CBRD-26325 에 남은 조사 결과(page latch 시간 한도 10 ms, 세션 200개 INSERT)에서 #7353 이전 판은 6/6 heap header 시간 초과, develop 은 0/5 였다. 이 결과와 이 분석이 맞는다.

다만 develop 에서도 `file_alloc ()` 은 파일 header 를 WRITE 로 쥔 채 `file_perm_expand () → disk_reserve_sectors ()` 를 부른다. 그래서 develop 에서는 병목이 파일 header 쪽에 남아 있을 수 있다 (확인하지 않음).

## 로컬 재현

자세한 절차와 원본 로그는 로컬 증거 폴더 `~/.local/share/cubrid-evidence/CBRD-27323/repro/` 에 있다. 재현 드라이버는 이 디렉터리의 [`repro/run_rounds_gate.sh`](repro/run_rounds_gate.sh) 다. 자식 프로세스 N개를 FIFO 앞에 세워 두었다가 동시에 출발시키므로, 실제 동시 INSERT 수가 N 에 가까워진다.

설정: DB `ttdb`(`--db-volume-size=20m --log-volume-size=20m`), `[@ttdb] max_clients=2000`, `checkpoint_interval=1440min`, 테이블 `ttbl(c char(2048))` (heap header page = 1|257, 파일 header = 1|256, `show heap header of ttbl` 로 확인).

| 실행 | latch 시간 한도 | 부하 | 결과 |
|---|---|---|---|
| E1a | 2000 ms | 500 × 10회, 동시 출발 아님 | 5000건 성공. 실제 동시성은 약 100 이하 |
| E1b | 2000 ms | 500 × 10회, 동시 출발 | 5000건 성공, 시간 초과 없음 |
| E1c | 2000 ms | 1000 × 10회, 동시 출발 | 10000건 성공, 시간 초과 없음. 확장 0.78/0.95/1.45초 |
| E1d | 500 ms | 1000, 동시 출발 | **1회차에 서버 중단**. 2.15초 확장 중 (1\|257) 시간 초과 |
| E1e | 500 ms, gdb 연결 | 1000, 동시 출발 | 1~8회차 성공, **9회차에 중단**. SIGABRT 에서 gdb 로 확인 후 gcore |
| E2 | 300000 ms (기본값) | 1000 × 15회, 동시 출발 | 15000건 성공, 시간 초과 없음. 볼륨 추가 1.68초, 확장 1.21초 |

E1d 와 E1e 는 JIRA 와 같은 assert(`page_buffer.c:6712 pgbuf_timed_sleep: Assertion '0' failed`), 같은 스택, `LATCH ON PAGE(1|257) TIMEDOUT` 을 냈다.

### 코어에서 본 latch 상태 (E1e)

| BCB | latch | fcnt | 보유자 | 대기자 |
|---|---|---|---|---|
| (1\|257) heap header | WRITE | 1 | 1명: tran 42, `fixed_at heap_file.c:3546` | WRITE 대기 31 (+ 중단한 스레드) |
| (1\|256) heap 파일 header | WRITE | 1 | 같은 tran 42, `fixed_at file_manager.c:5311` | READ 대기 838 (`file_get_type`) |

보유자(tran 42)의 스택:

```
heap_stats_find_best_page (heap_file.c:3672)
 -> heap_vpid_alloc (heap_file.c:4317) -> file_alloc -> file_perm_alloc
 -> file_perm_expand (file_manager.c:4580) -> disk_reserve_sectors -> disk_reserve_from_cache
 -> disk_extend (disk_manager.c:1828) -> disk_add_volume (disk_manager.c:2243)
 -> disk_format -> fileio_format -> fileio_create (".../ttdb_x002")
```

이벤트 로그도 같은 흐름이다. tran 42 의 `DISK_EXTEND ttdb_x001` 이 21:49:09.262 에 시작해 21:49:18.910 에 끝났고, 곧바로 `DISK_ADD_VOLUME ttdb_x002` 가 시작됐다. 첫 header 시간 초과는 확장 시작 464 ms 뒤에 났다 (한도 500 ms). gdb 없이 돌린 E1d 도 확장 시작 494 ms 뒤에 시간 초과가 났다.

### 주인 없는 latch 가 아니라고 본 근거

- fcnt=1, WRITE 이고, 보유자 목록에 그 페이지를 가진 스레드가 정확히 한 명 있으며, 그 스레드는 할당 경로를 실행 중이었다.
- 대기자는 모두 `request_latch_mode=PGBUF_NO_LATCH`, `resume_status=THREAD_PGBUF_SUSPENDED` 였다. 시간 초과 후 BCB mutex 를 기다려 스스로 대기열에서 빠지려는 정상 상태이고, 깨우기 유실이 아니다.

### debug 빌드가 첫 시간 초과 뒤에 상황을 더 악화시키는 점

시간 초과 경로는 `pgbuf_timed_sleep_error_handling ()` 이 BCB mutex 를 쥔 채 돌아온 뒤, `PGBUF_BCB_UNLOCK` 전에 `er_set (ER_PAGE_LATCH_TIMEDOUT)` 을 부른다. debug 빌드의 `er_set` 은 `er_Log_file_mutex` 아래에서 콜스택을 덤프한다 (프레임마다 addr2line `popen`). 코어에서 보유자의 `_er_log_debug ("Created volume ...")` 가 이 mutex 에서 막혀 있었다. 다만 debug 빌드에서는 첫 시간 초과가 이미 `assert (0)` 이므로, 이 효과는 트리거가 아니다.

### 왜 로컬 기본값에서는 재현되지 않았나

이 장비(debug, NVMe 계열 /home, 80 코어)에서 확장 하나는 0.8~2.2초였고(E1e 에서 gdb 연결 상태로 9.6초 한 번), 대기열이 몇 초 안에 비워졌다. QA 의 300초는 더 느리고 부하가 있는 장비에서 대기열 길이 × 보유 시간이 누적된 결과로 추정한다 (측정하지 않음).

## 11.4 에 있는 관련 결함

| 수정 | develop | release/11.4 | 27323 과의 관계 |
|---|---|---|---|
| CBRD-27739 [#8611](https://github.com/CUBRID/cubrid/pull/8611) (`79eab331e54349812e98cace6d0aeaeebf123d95`) 원인 A: 시간 초과 분기에서 entry lock 다시 잡기 | 머지됨 | **backport 안 됨**. `c447ed0` page_buffer.c 6668줄 분기가 entry lock 없이 `resume_status` 를 읽고, 쥐지 않은 lock 을 푼다 ([`thread_suspend_timeout_wakeup_and_unlock_entry ()`](https://github.com/CUBRID/cubrid/blob/c447ed0c96a7c96000a5dc3076fdf557b926fdbf/src/thread/thread_entry.cpp#L524) 는 시간 초과 때 lock 을 풀고 돌아온다) | 같은 서명을 낼 수 있는 별개 결함. 이 재현의 원인은 아님 |
| CBRD-27739 #8611 원인 B, CBRD-28163 #8587 | 머지됨 | 해당 없음 (11.4 에는 `atomic_latch`/`waiter_exists` 가 없음) | 없음 |
| CBRD-28191 #8670 interrupt wakeup 이 넘겨받은 latch 덮어쓰기 | 머지됨 | backport PR [#8854](https://github.com/CUBRID/cubrid/pull/8854) 진행 중 | 같은 서명을 낼 수 있음 |
| CBRD-28379, 27370, 28389, 27630, 28171, 28426, 28689 | 머지됨 | 해당 없음이거나 순수 INSERT 부하와 무관 | 없음 |

`c447ed0..1e7b71d8ad` 사이에 `page_buffer.c` 와 `src/thread/` 변경은 없다. `heap_file.c` 변경(CBRD-28274, CBRD-27826)은 이 경로와 무관하다.

## 결정과 후속

검토한 선택지:

| 선택지 | 브랜치 | 범위와 위험 | 27323 해소 |
|---|---|---|---|
| A. CBRD-26176 재설계 backport | release/11.4 | 매우 큼. develop 에서 regress 4건 (CBRD-27120, 27122, 27325, 27576) | 해소하지만 패치 대상 아님 |
| B. 11.4 에서 header 래치를 풀고 할당한 뒤 다시 잡기 | release/11.4 | 중~상. 할당 프로토콜, header 통계, ordered fix 규칙이 바뀐다. 다음 병목이 파일 header 로 옮겨갈 가능성 | 주 원인 해소 |
| C. debug `assert (0)` 정책 변경 | develop + 11.4 | 코드는 작지만 팀 정책 결정 필요 (CBRD-27356) | 코어만 사라지고 300초 철회는 남음 |
| D. TC 조정 (동시성 축소, 볼륨 미리 확보) | private-ex release/11.4 | 작음, QA 담당 | 트리거 회피 |
| E. CBRD-27739 원인 A hunk backport + CBRD-28191 #8854 | release/11.4 | 작음 | 별도 hardening |

결정 (2026-12-16, 담당자 승인): **11.4 엔진은 convoy 때문에 수정하지 않는다.** CBRD-27323 은 극단적 동시 INSERT 부하와 debug 전용 assert 가 만난 결과로 정리한다. C 는 CBRD-27356, D 는 QA(보고자), E 는 CBRD-27739 담당자에게 요청했다 (JIRA 코멘트 2026-12-16).

B 를 다시 검토한다면: 할당이 필요할 때 header 를 `pgbuf_ordered_unfix` 하고, `file_alloc` 을 래치 밖에서 수행한 뒤, header 를 다시 WRITE 로 잡아 bestspace 를 재확인하고 새 페이지를 hint 로 기록한다. 검증은 위 드라이버(1000 동시, 한도 500 ms)로 중단 0회를 20회 이상 확인하고, cbrd_25350_log 시나리오 1~6 의 건수 무결성, heap 관련 SQL/medium/shell 회귀, checkdb, 처리량 비교로 한다.
