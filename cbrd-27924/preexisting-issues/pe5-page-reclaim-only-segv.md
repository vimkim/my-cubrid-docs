# [compactdb] compactdb_page_reclaim_only=1 또는 2로 compactdb -S를 실행하면 NULL 스레드 엔트리로 SIGSEGV 종료한다

**한 줄 요약**: PR #8845(CBRD-27924) 자체 리뷰에서 범위 밖 기존 결함으로 확인된 문제다. 매뉴얼에 있는 서버 파라미터 `compactdb_page_reclaim_only`를 1 또는 2로 두면, `compactdb_start`가 스레드 엔트리를 얻기 전에 pass 2·3으로 건너뛴다. 그래서 `catalog_reclaim_space (NULL)`에서 release·debug 빌드 모두 segmentation fault가 난다. 이 이슈는 두 모드가 다시 동작하게 하는 것을 다룬다.

## Issue Triage

**이슈 수행 목적**: `compactdb_page_reclaim_only=1`(1단계 생략)과 `=2`(1·2단계 생략)로 실행한 `compactdb -S`가 매뉴얼에 적힌 단계만 수행하고 정상 종료해야 한다.

**이슈 수행 이유**: `compactdb_start`는 파라미터 값이 1이면 `phase2`로, 2이면 `phase3`로 `goto`한다([`compactdb.c:227-234`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L227-L234)). `thread_p = thread_get_thread_entry_info ()`는 그 뒤인 [`compactdb.c:241`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L241)에 있다. 두 모드 모두 `thread_p == NULL`인 채로 [`catalog_reclaim_space (thread_p)`](https://github.com/CUBRID/cubrid/blob/09a34bf50ca317cba348ee11144a18094b6ddddf/src/executables/compactdb.c#L322)에 닿고, 페이지 버퍼가 NULL 스레드 엔트리를 역참조한다. 빈 데이터베이스에서도 재현된다.

**영향**: 매뉴얼(`config.rst`의 `compactdb_page_reclaim_only`)이 안내하는 두 모드를 쓰는 운영자는 공간 회수를 전혀 할 수 없다. `cubrid compactdb`는 메시지 없이 exit 254로 끝나고, 실제 `cub_admin` 프로세스는 SIGSEGV(exit 139)와 core를 남긴다. SA 모드 프로세스가 커밋 전에 죽으므로 회복이 그 작업을 되돌린다. 이 재현에서 데이터 손상은 관찰하지 않았다. 기본값 0은 영향을 받지 않는다.

**이슈 수행 방안**: TBD - ANALYSIS 단계에서 해결 방안과 구현 범위를 결정한다.

---

## AI-Generated Context

## Description

### Test Build

- CUBRID 11.5.0.3197-09a34bf (64bit release build for Linux), develop `09a34bf50c`
- CUBRID 11.5.0.3186-7249e2e (64bit debug build for Linux), develop `7249e2e4b4`. `compactdb.c`는 두 커밋 사이에 바뀌지 않았다.

### Repro

```sh
cubrid createdb --db-volume-size=64M --log-volume-size=64M <db> en_US.utf8
cp $CUBRID/conf/cubrid.conf /path/pe5.conf
printf '\n[common]\ncompactdb_page_reclaim_only=2\n' >> /path/pe5.conf   # 1도 같다
CUBRID_CONF_FILE=/path/pe5.conf cubrid compactdb -S -v <db>; echo $?
CUBRID_CONF_FILE=/path/pe5.conf cub_admin compactdb -S <db>; echo $?
```

전체 스크립트(값 0, 1, 2를 차례로 실행): [`repro-pe5-page-reclaim-only.sh`](https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27924/preexisting-issues/evidence/repro-pe5-page-reclaim-only.sh)

### Expected Result

두 값 모두 rc=0으로 끝난다. 1이면 pass 2와 pass 3을, 2이면 pass 3만 수행한다.

### Actual Result

release 빌드와 debug 빌드의 결과가 같다.

```text
compactdb_page_reclaim_only=0 cubrid_compactdb_rc=0
compactdb_page_reclaim_only=0 cub_admin_rc=0
compactdb_page_reclaim_only=1 cubrid_compactdb_rc=254
... Segmentation fault (core dumped) CUBRID_CONF_FILE=$conf cub_admin compactdb -S "$DB" ...
compactdb_page_reclaim_only=1 cub_admin_rc=139
compactdb_page_reclaim_only=2 cubrid_compactdb_rc=254
... Segmentation fault (core dumped) CUBRID_CONF_FILE=$conf cub_admin compactdb -S "$DB" ...
compactdb_page_reclaim_only=2 cub_admin_rc=139
```

debug 빌드(`7249e2e4b4`)의 호출 스택:

```text
#0 cubthread::entry::get_pgbuf_tracker (this=0x0)                    thread_entry.hpp:418
#1 pgbuf_fix_debug (thread_p=0x0, ...)                               page_buffer.c:2583
#2 disk_get_volheader_internal (thread_p=0x0, volid=0, ...)          disk_manager.c:3309
#3 disk_is_page_sector_reserved_with_debug_crash (thread_p=0x0, ...) disk_manager.c:4336
#4 pgbuf_is_valid_page (thread_p=0x0, ...)                           page_buffer.c:11974
#5 pgbuf_fix_debug (thread_p=0x0, ...)                               page_buffer.c:2316
#6 file_get_num_user_pages (thread_p=0x0, vfid=<catalog_Id>, ...)    file_manager.c:6915
#7 catalog_reclaim_space (thread_p=0x0)                              system_catalog.c:2774
```

### Additional Information

- **처음 관찰한 곳**: PR #8845(CBRD-27924) 자체 리뷰(head `57c6925c23`)에서 head와 base `7249e2e4b4` 모두 재현됐다. 이 PR이 만든 결함이 아니다.
- **유래**: `thread_p` 설정 위치는 `616b1341a3`([CBRD-21796](https://jira.cubrid.org/browse/CBRD-21796), 스레드 기능 이전)에서 생겼다. `release/10.2`, `11.0`, `11.2`, `11.3`, `11.4`의 `compactdb.c`도 같은 순서(`goto`가 `thread_p` 설정보다 앞)다.
- **영향 버전**: 실행으로는 11.5(develop)만 확인했다. 위 소스 비교로는 10.2부터 모든 유지 버전에 해당할 가능성이 높지만, 해당 버전 빌드에서 실행하지는 않았다.
- **관련 이슈**: [CBRD-24426](https://jira.cubrid.org/browse/CBRD-24426)(Closed/Fixed, 2022)은 같은 SA 모드 compactdb에서 `thread_p == NULL`이 `pgbuf_fix_debug`까지 내려가 죽는 문제였다. 그 수정(`0be0082680`)은 `disk_update_instance` 경로에만 `thread_p`를 넘겼다. [CBRD-27965](https://jira.cubrid.org/browse/CBRD-27965)(Resolved/Fixed)는 그 수정이 남긴 `update_indexes` 경로의 NULL `thread_p`를 고쳤다. 이 이슈는 두 수정이 다루지 않은 `compactdb_page_reclaim_only` 모드의 `goto` 경로다.
- **ANALYSIS 확인 사항**: 값 1은 pass 1(삭제된 객체 참조를 NULL로 정리) 없이 pass 2(주소 회수)를 수행한다. 크래시를 고친 뒤에도, 정리되지 않은 참조가 재사용된 주소를 가리킬 수 있는지와 이 모드의 계약(매뉴얼 설명 포함)을 어떻게 둘지 판단이 필요하다.
