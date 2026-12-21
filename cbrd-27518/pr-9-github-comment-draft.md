[코드 리뷰] 커밋 `0be1cbad` 기준으로 PR #6의 논의/합의 사항 대조, C++ 모듈별 정독(온디스크·스토리지·TUI/모니터·CLI/CI/문서), 그리고 오프라인 static 빌드 및 CUBRID 11.5 실DB + ASan/UBSan 퍼징 121건까지 함께 확인했습니다.

전체적인 C++ 리팩터링 구조와 PR #6 주요 반영 사항(옵션 엄격 검증, `--warn-idle` 분리 및 temp 제외, `TDE` note 분리, `<=11.3` 8B 시프트, `10.1~11.0` 소켓 판정, `--deep` 섹터 단위 `DONTNEED`, `--bufmap` bit30 `FLUSHING`, PR #9 Greptile 9건 대응)은 대체로 잘 이관되었고, ASan+UBSan 121건 손상 볼륨/옵션 퍼징에서도 크래시·메모리 누수·JSON 깨짐 없이 안정적으로 동작했습니다.

다만 아래 P1 12건은 실사용 오진단·데이터 덮어쓰기·상태 누락과 직결되어 병합 전 수정이 필요해 `REQUEST_CHANGES`로 남깁니다.

---

### 병합 전 수정 필요 (P1)

1. `-o` 출력 보호(`f489e715`) 우회 — 분리 로그 경로의 `_dwb`/`_lgar*` 및 `-V` 제외 temp 볼륨(`_t*`) 덮어쓰기
   - 위치: `cub_volmap/src/app/VolmapApp.cpp:104-160`, `cub_volmap/src/storage/VolumeRepository.cpp:801-804`
   - `openSafeOutputFile()`이 `_dwb`/`_lgar*`를 `vols.baseDir()`에서만 찾고 `vols.activeLogPath()`의 디렉터리(`createdb --log-volume-path`로 분리된 로그 경로)는 보지 않아, 분리된 로그 디렉터리의 `_dwb`/`_lgar*`가 보호되지 않습니다. 또한 `-V 0` 등으로 필터링할 때 스킵된 `<db>_t*` temp 볼륨도 보호 목록에서 빠져 실제로 `-o` 지정 시 기존 볼륨/로그 파일이 0바이트 절단 후 덮어써지는 것을 재현했습니다.
   - 수정: `vols.activeLogPath()`의 부모 디렉터리와 `vols.baseDir()`/`vols.tempPath()`의 `<dbName>_t[0-9]*` 전체를 `-V` 필터와 무관하게 보호 목록에 포함해 주세요.

2. `RecordInspector::countPageDeadStats()`가 `PAGE_HEAP` slot 0과 `storage_format == 2` bestspace map slot 1을 dead 레코드로 오집계
   - 위치: `cub_volmap/src/storage/RecordInspector.cpp:1139-1168` (엔진 `src/storage/heap_file.c:205-324, 3981-3985, 21706-21716`)
   - `PAGE_HEAP` slot 0(`HEAP_CHAIN`/`HEAP_HDR_STATS`)은 `REC_HOME`이지만 앞 4바이트가 `class_oid.pageid`(리틀 엔디안)입니다. `i == 0`을 제외하지 않고 `OR_MVCC_FLAG_VALID_DELID (0x02)` 비트를 검사해 `(class_oid.pageid & 0x02) != 0`인 약 절반의 테이블에서 페이지마다 dead 카운트가 올라갑니다. 또한 `storage_format == 2` bestspace map 페이지의 slot 1(`HEAP_BSMAP_MAGIC = 0x50414D42`)은 첫 바이트가 `0x42`라 100% dead로 집계됩니다.
   - 수정: `PAGE_HEAP`에서 slot 0을 제외하고, `HEAP_PAGE_FLAG_BESTSPACE (0x1)` 또는 `HEAP_BSMAP_MAGIC` 페이지 전체를 dead 집계에서 제외해 주세요.

3. `RecordInspector::describeSlot()` / `describeSlotShort()`가 `PAGE_HEAP` slot 0을 `[OOS]`로 오표기
   - 위치: `cub_volmap/src/storage/RecordInspector.cpp:1422-1436, 1528-1538`
   - 같은 이유로 `PAGE_HEAP` slot 0 앞 4바이트(`class_oid.pageid`)에 `OR_RECORD_FLAG_HAS_OOS (0x08)`를 검사해 `10.1~11.4` 볼륨을 포함한 약 절반의 테이블에서 slot 0이 `[OOS]`로 표시됩니다.
   - 수정: `PAGE_HEAP` slot 0(및 bestspace map slot 1)을 전용 메타 레코드로 표시하고, `[OOS]` 판정은 `vol.hasOosStorageFormat() && slotid > 0`으로 제한해 주세요.

4. [PR #6 회귀] `_lgat` 릴리스 문자열 범위 검증(`10 <= maj <= 99`) 누락 및 오탐 릴리스의 `--check` 무력화
   - 위치: `cub_volmap/src/core/DatabaseConfig.cpp:649-678`, `cub_volmap/src/storage/VolumeLayout.cpp:44-47, 95-146`, `cub_volmap/src/storage/VolumeRepository.cpp:650-656`
   - PR #6에서 `mhoh3963` 님 지적(`10 <= maj <= 99`)으로 막았던 검증이 빠져, `_lgat` fallback에서 우연히 걸린 `"1.5"` 또는 `"21474837.0"` 같은 문자열이 유효 버전으로 채택됩니다(`verKey()`도 signed `int` 오버플로로 `BelowMin` 오판). 더 크게는, 볼륨 자체 프로브가 `11.5` 정상 레이아웃으로 판별해도 오탐된 `_lgat` 버전이 볼륨 전체를 `unsupportedVersion_`으로 덮어써 `--check`의 모든 무결성 소견을 생략하고 exit 2 대신 `findings: []`, exit 3을 내는 현상을 실측으로 확인했습니다.
   - 수정: `readActiveLogHeaderFromPath()`의 major/숫자 검증을 복구하고, `verKey()` 오버플로를 막으며, 미검증 fallback `_lgat` 문자열이 정상 볼륨 프로브 결과를 강등시키지 않도록 보완해 주세요.

5. CUBRID `10.0` 볼륨을 `V114Plus` (`11.4+`)로 오분류하고 `BelowMin`에서도 헤더를 신뢰함
   - 위치: `cub_volmap/src/storage/VolumeLayout.cpp:198-219, 355-379`, `cub_volmap/src/storage/Volume.cpp:498-552`
   - `v10.0` `DISK_VAR_HEADER`의 `next_volid..offset_to_vol_remarks` 오프셋(`124..130`)이 `11.4+`(`shift == 0`)와 동일해 `probeVolCreation()`이 `10.0` 볼륨을 `V114Plus`로 오판합니다. `BelowMin` 경로에서도 `total_sects == 64`이고 `free_pages`가 `1..16`이면 `stabTrusted = true`가 되어 엉뚱한 섹터 비트맵을 읽고, `10.0` `DISK_PERMVOL_INDEX_PURPOSE (1)`을 `TEMP (1)`로 오분류합니다.
   - 수정: `sect_npgs == 64`(offset 40) 및 `type <= 1`(offset 36)을 함께 확인하고, `BelowMin` 경로에서는 `10.1+` 헤더/`purpose`/`stab`을 신뢰하지 않도록 막아 주세요.

6. [PR #9 `ea8432d8`/`34568267` 후속] 기동 시 누락·확장·복구 볼륨의 교차 익스텐트 및 트래커 파일 영구 누락
   - 위치: `cub_volmap/src/storage/FileDiscovery.cpp:145-162, 460-481, 542-553, 789-856`
   - `walkExtdata()`가 `sv == nullptr`(기동 시 누락된 볼륨)나 라이브 확장(`vsid.sectid >= writeNSectTotal()`) 시에는 `sawSkippedVol = true`를 세우지 않아 `hdrLsa`가 캐시됩니다. `walkTracker()` 역시 `fv == nullptr`이나 `fv->refreshSkipped()`로 새 파일 등록을 건너뛰어도 `trkPages_`/`trkLsa_` 캐시를 유지하므로, 볼륨이 복구된 뒤에도 LSA가 변하기 전까지 해당 섹터/파일이 영구히 누락됩니다.
   - 수정: 위 두 경우에도 각각 `hdrLsa`/트래커 캐시 저장을 생략하고, `syncVolumeList()`에 새 볼륨이 추가될 때 트래커 캐시와 기존 파일 `hdrLsa`를 무효화해 주세요.

7. [PR #9 `34568267`/`1d1dd66e` 후속] `rescanLiveVolumes()` 부분 체인 복구 시 `skipped_` 소실 및 stale `chainNotes_`
   - 위치: `cub_volmap/src/storage/VolumeRepository.cpp:849-879, 910-967`
   - no-`vinf` 모드에서 `vol 1`만 복구되고 `vol 2`가 깨져 있으면 `eraseRecoveredSkip(1)`로 `skipped_`를 비운 뒤 `vol 2` 실패 시 새 `SkippedVolume`을 기록하지 않고 `break`해 불완전 상태가 사라집니다. `vinf` 리스캔도 신규 실패/제거 항목을 `skipped_`에 반영하지 않으며 기동 시 `chainNotes_`가 그대로 남습니다.
   - 수정: 초기 열기와 리스캔의 체인 워크/스킵·`chainNotes_` 갱신을 공통 로직으로 통합해 주세요.

8. VFID 제자리 재사용(`identityChanged`) 시 `walkTracker()` 캐시 적중 경로에서 이전 파일 `tracked` 상속
   - 위치: `cub_volmap/src/storage/FileDiscovery.cpp:460-486, 1467-1480`
   - `walkTracker()`가 LSA 캐시에 적중하면(`rfTrackerWalked_ == false`) `trkGen_`이 증가하지 않으므로, 같은 `refresh()`에서 VFID가 새 파일로 교체될 때 `f.trkSeen == trkGen_`이 우연히 맞아 이전 파일의 `tracked`(삭제 표시 포함)를 상속합니다.
   - 수정: `justTracked` 판정에 `rfTrackerWalked_`를 요구하고, 캐시 적중 시 교체된 파일의 `tracked`/`trkSeen`을 초기화해 다음 순회에서 확인하도록 해 주세요.

9. `WorkerPool` 프로그레시브 스캔 `commitPending`과 `r` 리스캔(`runWithListBarrier`) 경합 시 신규 볼륨 미스캔 완료
   - 위치: `cub_volmap/src/tui/WorkerPool.cpp:183-195, 427-430`, `cub_volmap/src/tui/InteractiveViewer.cpp:1265-1291`
   - 마지막 슬라이스 직후 `commitPending == true`(`ShadowOwner::Progressive`) 상태에서 `r`로 새 볼륨이 열리면 `listGen_`이 올라가도 `selectWorkerATaskLocked()` 185행 예외 때문에 Worker A가 그대로 `CommitPending` -> `finishScan()`을 실행해 새 볼륨 전체가 `?` 및 허위 `unknown_owner_sectors`로 남습니다.
   - 수정: `Progressive`도 `ctx.shadowListGen != listGen_`이면 `commitPending`을 취소하고 `Scanning`으로 재진입하게 해 주세요.

10. `ProcessMonitor::isValueOption()`이 CUBRID 불리언 플래그(`-d`, `-p`, `-u`, `-l`, `-s`)를 값 옵션으로 오분류
    - 위치: `cub_volmap/src/monitor/ProcessMonitor.cpp:150-172, 386-403` (엔진 `src/executables/utility.h`)
    - `compactdb -d <db>`, `restoredb -p/-u <db>`, `loaddb -l <db>`, `unloaddb -s/-d <db>` 등에서 `<db>`를 옵션 인자로 건너뛰어 실행 중인 유틸리티를 감지하지 못합니다.
    - 수정: 유틸리티별 값 옵션 테이블로 분리해 주세요.

11. `ProcessMonitor` bare `dbName` 충돌 (`11.1+`에서 `logLockPid` 미사용)
    - 위치: `cub_volmap/src/monitor/ProcessMonitor.cpp:365-372, 412-446, 467-525`
    - `_lgat`에 `F_GETLK`로 `logLockPid`를 구하고도 `11.1+`에서는 버리고 `/proc` 첫 `cub_server <dbName>`만 매칭합니다. 같은 이름의 다른 DB 서버가 떠 있을 때 백업/복제본 경로를 열어도 실행 중 서버로 오판하고 다른 인스턴스 I/O를 표시합니다.
    - 수정: `F_GETLK`를 항상 수행하고 `cub_server <dbName>` 후보 중 `logLockPid`와 일치하는 PID만 매칭(미잠금이면 오프라인으로 분류)해 주세요.

12. `DiskIoMonitor::sample()` `/proc/diskstats` 오류 시 `busy_` 영구 래치
    - 위치: `cub_volmap/src/monitor/DiskIoMonitor.cpp:218-231`
    - `readDiskstatsRow()` 실패로 `state_ = -1`이 될 때 `busy_`를 초기화하지 않아, 직전이 `busy_ == true`였으면 이후 자동 새로고침과 스캔 스로틀링이 영구 고정됩니다.
    - 수정: `state_ = -1` 전환 시 `busy_`와 메트릭을 초기화하고 일시적 `fopen` 오류(`EMFILE`/`EINTR`)는 영구 중단하지 않게 해 주세요.

---

### 함께 검토 권장 (P2 주요 항목)

- 스킵 볼륨 정리 불완전(`FileDiscovery.cpp:1257-1261, 1528-1532`): `w.owner[s] = -1`만 리셋하고 `w.alloc[s]`·`w.pagebm[s]`를 0으로 밀지 않아 무효화된 파일의 옛 페이지 비트가 살아 있는 할당으로 남습니다.
- `-i` hold 게이트 축소(`InteractiveViewer.hpp:125-128`, `2488-2501`): `deep || (autoRefresh && (residency || bufmap))` 조건으로 일반 `-i`나 `-i + a` 중에는 `ProcessMonitor::scan()` 자체가 멈춰 유틸리티/복구 일시정지가 동작하지 않습니다.
- JSON `schema_version: 1` 계약(`ProcessMonitor.cpp:499-504`, `JsonReporter.cpp:176-186`): `server.state`가 66자 문장(`"not registered with cub_master (...)"`)을 반환하며, top-level `bufmap.dirty`와 볼륨별 `unflushed_pages` 명칭이 다릅니다.
- `findOverflowOwnerFile()`(`RecordInspector.cpp:549-586`): `hf.rootPage` 대신 `fileid + 1/2`만 탐침하고 `ln >= 14`로 32B `HEAP_CHAIN`과 `HEAP_HDR_STATS`를 구분하지 못합니다.
- `storage_ondisk_layout.hpp` & 라이선스(`NOTICE:12-16, 33-34`, `release.sh:129-145`): `b983c7b3`에서 제거된 `vpid_find_nth_last`/`need_update_best_hint` 잔존, `storage_ondisk_layout.hpp` 상단 `Copyright 2008 Search Solution Corporation` 누락, static glibc 릴리스 타르볼 내 LGPL-2.1 §6 고지/라이선스 보완 필요.
- 볼륨/트래커/스냅샷/캐시 경계: `stab_first_page == 0` 허용 및 `AboveMax` `maxReasonableStab` 계산(`Volume.cpp:201, 325, 504`), `walkTracker()` TDE/`userSize`/`isStopped()` 정리(`FileDiscovery.cpp:494-509, 536`), `NULL_LSA` 캐시 키 처리(`FormatUtil.cpp:59-68`), `BufferPoolSnapshot` 중복 키 병합 및 `S_ISREG`/음수 헤더 체크(`BufferPoolSnapshot.cpp:48-64, 130-155`), `DeepScanner` `mmap`/`mincore` 실패 시 무경고 `DONTNEED` 소실(`DeepScanner.cpp:138-160`), `FdCache` `EINTR` 루프 및 `sameInode()` 검증(`FdCache.cpp:100-165`), `copyShadowToRead()` 전체 벡터 복사(`FileRegistry.cpp:264-335`).
- TUI·모니터·CLI·CI 위생:
  - 보류된 `DrilldownOverlay.cpp:623` P2는 콜드 페이지 1회 읽기 외에 `warmSector` 타임아웃 시 반쪽 프레임, 프레임당 최대 6회 중복 읽기, 마우스 릴리즈(`m`) 이중 렌더, OVF 512페이지 동기 스캔까지 함께 정리하면 좋겠습니다.
  - `TerminalGuard` `SIGTSTP`/`SIGCONT` 미처리, `readEscapeBytes()` `SIGWINCH` `EINTR` 단축키 누수, `drawInfoBox()` `" +"` 자기 절단 및 소형 터미널(`36x17` 이하) 침범.
  - `DiskIoMonitor` 컨테이너/overlayfs에서 `/proc/<pid>/io` 수집까지 꺼지는 문제 및 PID 변경 첫 틱 `0.0 MB/s` 표시.
  - `Options.cpp` `-w 1..9`가 80열로 튀는 비단조 동작 및 `-o ""`/`-B ""` 무경고 무시.
  - `tools/update-headers.sh:129` `refs/tags/$WANT_REF^{}` 누락(annotated tag), CI 워크플로의 top-level `contents: write` 범위 축소 및 `$GITHUB_OUTPUT`/`release.sh:65` 멀티라인 입력 방어, `build_standalone.sh` 경로 공백/로그 분리, PR #6 `tools/check-*.sh` 수준 회귀 테스트 복원, `README.md`/`usage.md`의 `cub_top`(PR #7) 미병합 안내 추가.
