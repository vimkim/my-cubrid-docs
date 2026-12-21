# CUBRID/cubrid-contrib#9 코드 리뷰 보고서 (`cub_volmap`, CBRD-27518)

- **대상 PR**: [CUBRID/cubrid-contrib#9](https://github.com/CUBRID/cubrid-contrib/pull/9) (`[CBRD-27518] Volume file mapping viewer utility`)
- **검토 기준 커밋**: `0be1cbad8a797654c4442febb82e84f0bc848b89` (`cub_volmap` 브랜치, 12 commits / 98 files / `+31,921`)
- **기준선**:
  - 이전 리뷰 PR: [CUBRID/cubrid-contrib#6](https://github.com/CUBRID/cubrid-contrib/pull/6) (`67ac409` / `a4c80e7`, 인라인 147건·리뷰 92건·코멘트 23건)
  - 엔진 소스 기준: `CUBRID/cubrid` `develop` (`ee957d8b63`), 벤더링 기준 (`b983c7b38676e1e2191b2881a6f4a74aa8053345`), 과거 릴리스 태그(`v10.0`–`v11.4`)
- **검토일**: 2026-12-21
- **판정**: **REQUEST_CHANGES** (`0 P0` / `12 P1` / `14 P2` / `5 P3`)

---

## 1. 검증 범위 및 실측 요약

PR #6의 단일 C 파일(`volmap.c`, ~1.3만 줄)을 PR #9에서 모듈형 C++17(`cub_volmap/src/{ondisk,storage,analysis,monitor,core,render,app,tui}`)과 벤더링 헤더(`third_party/cubrid_headers/`), 릴리스 CI로 전면 재작성했습니다. 다음 6개 영역을 병렬 정독 및 실측으로 검증했습니다.

1. **PR #6 회귀·합의 이관 감사**: `hgryoo`(10/08, 10/13, 10/23), `mhoh3963`(10/01~10/19), `hiclass` 자체 수정(10/21), Greptile(`a4c80e7` 및 PR #9 10건) 추적
2. **온디스크 레이아웃·엔진 대조**: `v10.0`~`develop` 실소스 대비 구조체 크기/오프셋/비트필드 및 `RecordInspector`·`VolumeLayout`·`Volume` 검증
3. **스토리지 상태머신·캐시**: `VolumeRepository`, `FileDiscovery`, `FileRegistry`, `DeepScanner`, `BufferPoolSnapshot`, `FdCache` 감사
4. **TUI·동시성·모니터**: `WorkerPool` 락/상태 경합, `InteractiveViewer`, `DrilldownOverlay`, `TerminalGuard`, `ProcessMonitor`, `DiskIoMonitor` 감사
5. **CLI·렌더러·CI·라이선스·문서**: `Options`, `DatabaseConfig`, `VolmapApp`, `DiagnosticsEngine`, `JsonReporter`, 워크플로/스크립트, `LICENSE`/`NOTICE`/문서 감사
6. **실빌드·헤더 드리프트·ASan/UBSan 실측 퍼징**:

| 검증 항목 | 결과 | 비고 |
|---|---|---|
| 오프라인 static 빌드 (`tools/build_standalone.sh`) | **PASS (exit 0)** | 컴파일 경고 0건, fully static x86-64 ELF (`b983c7b38676`) |
| `SRC=develop` 빌드 (`ee957d8b6339`) | **PASS (exit 0)** | 경고 0건 |
| `SRC` + `BUILD` (`config.h` 포함) 빌드 (`bbc320accddd`) | **PASS (exit 0)** | 경고 0건, static ELF |
| `clang++ 23.1.5` ASan + UBSan + LSan 빌드 | **PASS (exit 0)** | `-fsanitize=address,undefined` 링크 및 실행 정상 |
| `tools/update-headers.sh --check` vs `develop` | **exit 2** | `error_code.h` 등 무관한 변경만 존재, `storage_ondisk_layout.hpp` **struct/field/enum 드리프트 0건** |
| 실 DB 생성(2볼륨 11.5 `voltest`, 91 files) + `smoke-test.sh` | **PASS (exit 0)** | 볼륨 직접/vinf/DB명 입력 모두 통과, JSON `schema_version=1` 확인 |
| ASan+UBSan CLI/손상볼륨 퍼징 **121건** + `-o` 보호 11건 | **121/121 PASS** | 크래시 0, 타임아웃 0, ASan/UBSan/LSan 오류 0, JSON 파싱 오류 0, 입력 파일 `sha256sum` 100% 보존 |

---

## 2. PR #6 → PR #9 이관 추적 요약

PR #6의 핵심 리뷰·합의 사항 49건을 전수 추적한 결과, 대부분이 C++ 리팩터링에 잘 반영되었습니다.

- **정상 이관 확인**:
  - PR #6 Greptile `a4c80e7` 6건(`ctx.skipped` UAF, 블록 장치 자동 새로고침 타이머 덮어쓰기, LSA 캐시 적중 시 델타 프로브 누락, `walkExtdata` 불완전 `hdrLsa` 캐시, `VM_NOTE` 2048B JSON 잘림, 동기 `discoverTracker()` 블로킹) 모두 해결
  - `hgryoo` 10/23 항목(`--warn-idle` 단독 시 `idle_over_threshold`만 exit 2 분리 및 temp 볼륨 제외, 잘못된 `-V`/`--warn-idle` 값 exit 1, TDE `notes[]` 분리, `mincore` 신뢰 검증, `schema_version: 1` 도입, `cubrid volmap`/`--no-overlay` 잔재 제거) 코드 반영 확인
  - `mhoh3963` 항목(`<=11.3` `vol_creation` 8B 시프트, `10.1` 8B 워터마크 없음, 워터마크 다수결, `10.1~11.0` 소켓 판정 제한 + `F_GETLK`, `--deep` 섹터/readahead 범위 `DONTNEED`, `--bufmap` bit30 `FLUSHING`, 트래커 해시 $O(1)$ 조회) 반영 확인
  - `hiclass` 10/21 자체 수정(`PGBUF_TEMP_LSA` 캐시 우회, 트래커 순환/4096 상한/세대 초기화, 64비트 페이지 ID, 32비트 `diskstats`, `\xb7f` 수정) 이관 확인
- **퇴행 / 부분 반영 (상세는 아래 P1/P2/P3 참조)**:
  - **퇴행**: `_lgat` 릴리스 문자열 범위 검증(`10 <= maj <= 99`) 누락 + 오탐 릴리스가 정상 `--check` 소견을 무력화(**P1-4**), `tools/check-*.sh` 회귀 테스트 스위트 누락(**P2-14**), README S1/S2 시나리오·모드별 읽기량 표·`checkdb`/`spacedb`/`diagdb` 비교표 축소 삭제(**P3-1**)
  - **부분 반영**: `-i` hold 게이트 조건 축소(**P2-2**), JSON `server.state` 문장 문자열 및 `bufmap.dirty` 명칭(**P2-3**), `storage_ondisk_layout.hpp` `b983c7b3` 미반영(`vpid_find_nth_last`, `need_update_best_hint`)(**P2-6**), `--bufmap` 문서의 미병합 PR #7 링크 부재(**P3-1**)

---

## 3. P1 — 병합 전 수정 필요 (12건)

### P1-1. `-o` 출력 보호(`f489e715`) 우회: 별도 로그 디렉터리의 `_dwb`/`_lgar*` 및 `-V` 제외 temp 볼륨(`_t*`) 덮어쓰기 가능
- **위치**: `cub_volmap/src/app/VolmapApp.cpp:104-160`, `cub_volmap/src/storage/VolumeRepository.cpp:801-804` (엔진 참조: `cb/develop/src/transaction/log_page_buffer.c:4935-4959`)
- **메커니즘**: `openSafeOutputFile()`은 `_lginf`/`_dwb`/`_bkvinf`/`_lgar*` 보호 대상을 `vols.baseDir()`(데이터 볼륨 디렉터리)에서만 탐색합니다. `createdb --log-volume-path`로 로그 디렉터리가 분리된 환경에서는 `_vinf`에 `_dwb`와 `_lgar*`가 기록되지 않으므로 보호 목록에서 빠집니다. 또한 `-V 0` 등으로 필터링할 때 `VolumeRepository::scanTempDir()`가 선택되지 않은 `<db>_t*` temp 볼륨을 스킵하므로 역시 보호 목록에서 누락됩니다.
- **근거 (실측 재현)**:
  - 분리된 로그 경로 `logs2/`의 `v9db_dwb`, `v9db_lgar000`에 `-o` 지정 시 모두 `exit 0`으로 기존 파일이 `cub_volmap` 출력으로 덮어써짐.
  - `-V 0 -o .../db2/v9db_t32766 .../db2/v9db_vinf` 실행 시 `exit 0`으로 50MB temp 볼륨이 975바이트 텍스트로 절단되어 이후 실행에서 `shorter than one page` 실패.
- **수정 방향**: `vols.activeLogPath()`의 부모 디렉터리(`logDir`)에서도 동일하게 `_lginf`/`_dwb`/`_bkvinf`/`_lgar*`를 보호 목록에 추가하고, `vols.baseDir()` 및 `vols.tempPath()` 내 모든 `<dbName>_t[0-9]*` 파일을 `-V` 필터와 무관하게 보호 목록에 추가합니다. (`CUBRID_CONF_FILE`/`$CUBRID/conf/cubrid.conf` 포함 권장.)

### P1-2. `RecordInspector::countPageDeadStats()`가 `PAGE_HEAP` slot 0과 `storage_format == 2` bestspace map slot 1을 dead MVCC 레코드로 오집계
- **위치**: `cub_volmap/src/storage/RecordInspector.cpp:1139-1168`, 호출처 `PreviewPanel.cpp:140, 444` (엔진 참조: `cb/develop/src/storage/heap_file.c:205-235, 248-249, 288-297, 312-324, 3981-3985, 21706-21716`)
- **메커니즘**:
  1. `PAGE_HEAP` 페이지의 slot 0(`HEAP_HEADER_AND_CHAIN_SLOTID`)은 `REC_HOME`으로 저장되지만 앞 4바이트가 `OR` 객체 헤더가 아닌 리틀 엔디안 `class_oid.pageid`입니다. `countPageDeadStats()`가 `i == 0`을 건너뛰지 않고 `(__builtin_bswap32(w) >> 24) & 0x02`(`OR_MVCC_FLAG_VALID_DELID`)를 검사하므로 `(class_oid.pageid & 0x02) != 0`인 약 50%의 테이블에서 모든 힙 페이지마다 slot 0이 dead 레코드로 집계됩니다.
  2. CUBRID 11.5 `storage_format == 2`(CBRD-27761)의 bestspace map 페이지는 `PAGE_HEAP` 타입에 slot 1(`HEAP_BESTSPACE_ENTRIES_SLOTID`, `REC_HOME`) 앞 4바이트가 `HEAP_BSMAP_MAGIC = 0x50414D42`입니다. 리틀 엔디안 첫 바이트 `0x42`는 `0x42 & 0x02 == 0x02`가 항상 참이므로 bestspace map 페이지가 100% dead 레코드로 오집계됩니다.
- **수정 방향**: `pr->ptype == PAGE_HEAP`일 때 `i == 0`을 건너뛰고, slot 0(`HEAP_CHAIN` flags의 `HEAP_PAGE_FLAG_BESTSPACE = 0x1` 또는 `storageFormat >= 2`에서 slot 1 `HEAP_BSMAP_MAGIC`)이 bestspace map 페이지이면 페이지 전체를 dead 통계에서 제외합니다.

### P1-3. `RecordInspector::describeSlot()` / `describeSlotShort()`가 `PAGE_HEAP` slot 0을 `[OOS]`로 오표기
- **위치**: `cub_volmap/src/storage/RecordInspector.cpp:1422-1436, 1528-1538`
- **메커니즘**: `describeSlot()`/`describeSlotShort()` 역시 `PAGE_HEAP` slot 0(`class_oid.pageid`)에 대해 `(__builtin_bswap32(w) >> 24) & 0x08`(`OR_RECORD_FLAG_HAS_OOS`)를 검사합니다. 그 결과 OOS 기능이 아예 없는 `10.1~11.4`(`storage_format == 0`) 볼륨을 포함해 `(class_oid.pageid & 0x08) != 0`인 약 50% 테이블의 힙 slot 0이 `[OOS]`로 표시됩니다.
- **수정 방향**: `pr->ptype == PAGE_HEAP && slotid == 0`을 `HEAP_HDR_STATS`/`HEAP_CHAIN` 전용으로 표시하고(bestspace map slot 1 포함), `OR_RECORD_FLAG_HAS_OOS` 검사는 `vol.hasOosStorageFormat() && slotid > 0`으로 제한합니다.

### P1-4. [PR #6 회귀] `_lgat` 릴리스 검증(`10 <= maj <= 99`) 누락, `verKey()` signed `int` 오버플로 UB, 오탐 릴리스의 정상 볼륨 `--check` 무력화
- **위치**: `cub_volmap/src/core/DatabaseConfig.cpp:649-678`, `cub_volmap/src/storage/VolumeLayout.cpp:44-47, 95-146`, `cub_volmap/src/storage/VolumeRepository.cpp:465-471, 650-656`, `cub_volmap/src/storage/Volume.cpp:542`
- **메커니즘**:
  1. PR #6(`mhoh3963` 2026-10-06)에서 수정했던 `_lgat` `10 <= maj <= 99` 범위 검증이 `DatabaseConfig::readActiveLogHeaderFromPath()`에서 누락되어 바이너리 타임스탬프 등에서 우연히 걸린 `"1.5\0"`이나 `"21474837.0\0"`까지 수용합니다.
  2. `VolumeLayoutDetector::resolveVersion()`도 `maj` 상한이 없고 `verKey()`가 `maj * 100 + min`을 signed `int`로 계산해 `maj >= 21474837`에서 UB로 음수 래핑(`BelowMin` 오판)이 발생합니다.
  3. 정상 `11.5` 볼륨에 대해 `probeVolume()`이 레이아웃을 판별했음에도 `_lgat`에서 오탐된 비정상 버전이 있으면 `VolumeRepository::resolveAndOpen()`이 `unsupportedFromLog = true`로 모든 볼륨을 `unsupportedVersion_`으로 덮어쓰고, `DiagnosticsEngine::evaluate()`가 모든 `--check` 무결성 검사를 생략해 exit code 2 대신 `findings: []`, exit `3`을 반환합니다.
- **근거 (실측 재현)**:
  - 정상 `11.5` 테스트 볼륨(미소유 섹터 1로 `--check` 시 `unknown_owner_sectors` exit `2`가 나와야 함)의 `_lgat` fallback 위치에 `"1.5\0"` 또는 `"21474837.0\0"` 주입 시 모두 `exit 3`, `applied_spec: "10.1"`, `findings: []` 출력 확인.
- **수정 방향**: `readActiveLogHeaderFromPath()`에서 합리적인 major 범위(예: `9 <= maj <= 99`)와 순수 숫자 세그먼트를 검증하고, `resolveVersion()`은 `int64_t` `verKey` 및 `maj` 상한을 적용하며, 볼륨 헤더 프로브가 성공한 경우 미검증 fallback `_lgat` 문자열로 레이아웃을 강제 강등하지 않도록 제한합니다.

### P1-5. CUBRID `10.0` 볼륨을 `V114Plus` (`11.4+`)로 오분류하고, `BelowMin` 경로에서도 헤더 오독(`stabTrusted=true`, `INDEX` → `TEMP`)
- **위치**: `cub_volmap/src/storage/VolumeLayout.cpp:198-219, 355-379`, `cub_volmap/src/storage/Volume.cpp:498-552` (엔진 참조: `v10.0:src/storage/disk_manager.h`, `v10.0:src/compat/dbdef.h:79-89`)
- **메커니즘**:
  1. `v10.0`의 `DISK_VAR_HEADER`는 `next_volid..offset_to_vol_remarks` 오프셋이 `124..130`으로 `11.4+` `DISK_VOLUME_HEADER`(`shift == 0`)와 정확히 일치합니다. `probeVolCreation()`이 `sect_npgs`(offset 40)나 `type`(offset 36)를 보지 않으므로 `_lgat` 없는 `10.0` 볼륨을 `V114Plus`로 오인해 실패합니다.
  2. `_lgat`이 있어 `BelowMin`으로 들어가더라도 `Volume::openAndParse()`가 `v10.0` 오프셋 `40`(`total_sects == 64`인 16MB/64MB 볼륨)과 오프셋 `56`(`free_pages`가 `1..16`인 경우)을 `sect_npgs`와 `stab_npages`로 믿고 `stabTrusted = true`로 진행해 엉뚱한 섹터 테이블을 읽으며, 오프셋 `32`의 `DISK_PERMVOL_INDEX_PURPOSE (1)`을 `DB_TEMPORARY_DATA_PURPOSE (1)`로 오판합니다.
- **수정 방향**: `probeVolume()`/`parseChainHeader()`에서 `vhdr->sect_npgs == 64` 및 `vhdr->type <= 1` 조건을 확인하고(offset 36이 `64`이고 offset 40이 `!= 64`이면 `< 10.1`), `BelowMin` 경로에서는 `stabTrusted`를 `false`로 유지하며 `10.1+` `purpose`/`DISK_VOLUME_HEADER` 필드를 신뢰하지 않도록 수정합니다.

### P1-6. [PR #9 `ea8432d8`/`34568267` 불완전 수정] 기동 시 누락·확장·복구 볼륨의 교차 익스텐트(`walkExtdata`) 및 트래커 파일(`walkTracker`) 영구 누락
- **위치**: `cub_volmap/src/storage/FileDiscovery.cpp:145-162, 460-481, 542-553, 789-856`, `cub_volmap/src/tui/InteractiveViewer.cpp:1212-1217, 1269-1274`
- **메커니즘**:
  1. `ea8432d8`은 `sv != nullptr && sv->refreshSkipped()`만 처리했고, 기동 시 볼륨이 빠져 `sv == nullptr`이거나 라이브 확장으로 `vsid.sectid >= sv->writeNSectTotal()`인 경우는 `sawSkippedVol = true`를 설정하지 않아 `f.hdrLsa`가 캐시됩니다. 이후 `rescanLiveVolumes()`로 해당 볼륨이 열려도 기존 파일은 `hdrLsa` 캐시를 타고 `walkExtdata()`를 건너뛰어 교차 볼륨 섹터가 영구히 미소유(`owner = -1`)로 남습니다.
  2. `walkTracker()` 역시 `fv == nullptr` 또는 `fv->refreshSkipped()`로 새 파일 등록을 건너뛴 뒤에도 `trkPages_`/`trkLsa_`를 유효 캐시로 유지합니다. 볼륨 복구 후 트래커 페이지 LSA가 안 바뀌면 LSA 캐시 경로가 작동해 1..63번 페이지에 헤더가 있는 새 파일이 영구히 누락됩니다. (`syncVolumeList()`도 신규 볼륨 추가 시 `trkPages_`/`hdrLsa`를 무효화하지 않음.)
- **수정 방향**: `walkExtdata()`에서 `sv == nullptr || sv->refreshSkipped() || vsid.sectid < 0 || vsid.sectid >= sv->writeNSectTotal()` 시 `sawSkippedVol = true`로 두고, `walkTracker()`에서 `fv == nullptr` 또는 `fv->refreshSkipped()`로 스킵이 발생하면 `trkPages_`/`trkLsa_`를 비우며, `syncVolumeList()`에서 새 볼륨이 추가되면 트래커 캐시 및 기존 파일 `hdrLsa`를 무효화합니다.

### P1-7. [PR #9 `34568267`/`1d1dd66e` 불완전 수정] `rescanLiveVolumes()` 부분 체인 복구 시 `skipped_` 소실 및 `chainNotes_` stale 유지
- **위치**: `cub_volmap/src/storage/VolumeRepository.cpp:849-879, 910-967`
- **메커니즘**:
  1. no-`vinf` 모드(`vol 0 -> vol 1 -> vol 2`)에서 `vol 1` 누락으로 기동했다가 `vol 1`만 복구되고 `vol 2`가 계속 깨져 있으면, `rescanLiveVolumes()`가 `vol 1`을 연 직후 `eraseRecoveredSkip(1)`로 `skipped_`를 비운 뒤 `vol 2` 실패 시 새 `SkippedVolume`이나 `chainNotes_`를 기록하지 않고 `break`합니다. 결과적으로 불완전 체인이 완전 정상(skipped 0)으로 보고됩니다.
  2. `vinf` 리스캔 경로도 새로 실패한 볼륨을 `skipped_`에 추가하거나 `vinf`에서 제거된 항목을 정리하지 않으며, 복구 후에도 기동 시의 옛 `chainNotes_` 문자열이 지워지지 않습니다.
- **수정 방향**: `resolveAndOpen()`과 `rescanLiveVolumes()`가 체인 워크/스킵 갱신/복구 시 `chainNotes_` 정리를 공통 헬퍼로 처리하도록 통합합니다.

### P1-8. VFID 제자리 재사용(`identityChanged`) 시 `walkTracker()` LSA 캐시 적중 경로에서 이전 파일의 `tracked`/삭제 상태 상속
- **위치**: `cub_volmap/src/storage/FileDiscovery.cpp:460-486, 1467-1480`
- **메커니즘**: `walkTracker()`가 LSA 캐시에 적중해 조기 반환(`rfTrackerWalked_ = false`)하면 `trkGen_`이 증가하지 않습니다. 같은 `refresh()` 내 `fi` 루프에서 파일이 교체(`identityChanged == true`)되면 `f.trkSeen == trkGen_`이 여전히 이전 파일의 세대 번호와 같아 참이 되며, 새 파일이 이전 파일의 `f.tracked`(심지어 `2 = marked deleted`)를 잘못 상속합니다.
- **수정 방향**: `justTracked` 조건에 `rfTrackerWalked_`를 포함하고, `!rfTrackerWalked_`이면 `f.tracked = 0; f.trkSeen = 0;`으로 초기화한 뒤 트래커 재순회를 유도합니다.

### P1-9. `WorkerPool` 프로그레시브 스캔 `commitPending`과 `r` 리스캔(`runWithListBarrier`) 경합 시 신규 볼륨 미스캔 완료 처리
- **위치**: `cub_volmap/src/tui/WorkerPool.cpp:183-195, 250-277, 427-430`, `cub_volmap/src/tui/InteractiveViewer.cpp:1265-1291`
- **메커니즘**: Worker A가 마지막 슬라이스를 끝냈지만 UI가 바빠 `ctx.commitPending = true`(`ShadowOwner::Progressive`)로 풀린 상태에서 사용자가 `r`을 누르면 `runWithListBarrier()`가 새 볼륨을 추가하고 `listGen_++`를 올립니다. 그러나 `selectWorkerATaskLocked()`(185행)가 `ShadowOwner::Progressive`에 대해 `shadowListGen != listGen_` 무효화를 예외 처리했기 때문에, Worker A가 즉시 `CommitPending`으로 진입해 `finishScan()`을 호출해 버립니다. 신규 볼륨의 모든 예약 섹터가 `?`로 남고 허위 `unknown_owner_sectors` 경고가 발생합니다.
- **수정 방향**: `ctx.commitPending && ctx.shadowOwner == ShadowOwner::Progressive && ctx.shadowListGen != listGen_`인 경우 `ctx.commitPending = false`로 내려 Worker A가 `Scanning`으로 들어가 신규 볼륨을 스캔한 뒤 `finishScan()`하도록 수정합니다.

### P1-10. `ProcessMonitor::isValueOption()`이 CUBRID 불리언 플래그(`-d`, `-p`, `-u`, `-l`, `-s`)를 값 옵션으로 오분류해 유틸리티 감지 실패
- **위치**: `cub_volmap/src/monitor/ProcessMonitor.cpp:150-172, 386-403` (엔진 참조: `cb/develop/src/executables/utility.h:1149, 1165, 1175, 1218, 1222, 1435, 1493, 1495, 1551`)
- **메커니즘**: `isValueOption()`이 유틸리티 구분 없이 `DupoLFEPBlsidt`를 모두 인자 받는 옵션으로 간주해 다음 `argv`를 건너뜁니다(`k++`). 이로 인해 `cubrid compactdb -d <db>`, `restoredb -p <db>` / `-u <db>`, `loaddb -l <db>`, `unloaddb -s <db>` / `-d <db>` 등 DB명 바로 앞에 불리언 단축 플래그가 올 때 `<db>`를 옵션 값으로 소비해 실행 중인 유틸리티를 놓칩니다.
- **수정 방향**: 유틸리티 이름(`argv[1]`)별 옵션 테이블 `isValueOption(utilName, arg)`로 분리하고 값 받는 long 옵션(`--level`, `--thread-count` 등)도 함께 반영합니다.

### P1-11. `ProcessMonitor` bare `dbName` 충돌: `11.1+`에서 `logLockPid`를 무시하고 첫 `cub_server <dbName>`만 매칭
- **위치**: `cub_volmap/src/monitor/ProcessMonitor.cpp:365-372, 412-446, 467-525` (엔진 참조: `cb/develop/src/storage/file_io.c:918-978`)
- **메커니즘**:
  1. `/proc` 스캔이 `dbName == argv[1]`인 첫 `cub_server` PID만 저장하고 중단합니다.
  2. `_lgat`에 `fcntl(F_GETLK)`를 수행해 `np.logLockPid`를 구하고도 `serverRegistered == 1`(`11.1+`)에서는 전혀 사용하지 않습니다.
  3. 그 결과 동일 호스트에서 다른 경로의 `cub_server <dbName>`가 떠 있는 상태에서 백업/복제본(`/tmp/copy/<db>`)을 열면 오프라인 사본인데도 라이브 서버가 실행 중인 것으로 오판하고 엉뚱한 프로세스의 `/proc/<pid>/io`를 출력합니다. 동일 DB명 다중 인스턴스나 `/proc` `hidepid` 환경에서도 오판이 발생합니다.
- **수정 방향**: `_lgat` `F_GETLK`를 항상 수행하고, `cub_server <dbName>` 후보 PID 목록 중 `logLockPid`와 일치하는 프로세스를 선택하며, `_lgat`에 락이 없으면(`logLockPid == 0`) 다른 경로의 `cub_server`를 이 DB에 귀속시키지 않도록 수정합니다.

### P1-12. `DiskIoMonitor::sample()`이 `/proc/diskstats` 오류 시 `busy_`를 초기화하지 않아 영구 래치됨
- **위치**: `cub_volmap/src/monitor/DiskIoMonitor.cpp:218-231`, `InteractiveViewer.cpp:2602-2606`, `WorkerPool.cpp:401-403`
- **메커니즘**: `readDiskstatsRow()`가 일시적 `EMFILE`/장치 리매핑 등으로 실패하면 `state_ = -1`로 설정하고 즉시 반환하면서 `busy_`를 `false`로 내리지 않습니다. 직전 틱이 `busy_ == true`였다면 이후 프로세스 종료 시까지 자동 새로고침(`a`)이 영구 중단되고 스캔이 512섹터+200ms로 영구 스로틀링됩니다.
- **수정 방향**: `state_ = -1` 전환 시 `busy_.store(false)` 및 `utilPct_`/`queue_`/`mbS_`를 초기화하고, 일시적 `fopen` 오류(`EMFILE`/`EINTR`)는 영구 비활성화하지 않도록 분리합니다.

---

## 4. P2 — 권고 / 주요 개선 (14건)

1. **`FileDiscovery` 스킵 볼륨 `owner[] = -1` 초기화 시 `alloc[]`/`pagebm[]` 미초기화 (`79a2d564`/`0be1cbad` 누락)**
   - `FileDiscovery.cpp:1257-1261, 1528-1532`: `w.owner[s] = -1`만 지우고 `w.alloc[s]`·`w.pagebm[s]`를 0으로 밀지 않아, `PreviewPanel`(`115-119`), `CellModel`(`90-96`), `Volume::updateHwm`(`856`), JSON/배치 할당 합계가 무효화된 파일의 옛 페이지 비트를 계속 살아 있는 할당으로 취급합니다.
2. **대화형 `-i` hold 게이트 축소 (PR #6 합의 후퇴)**
   - `InteractiveViewer.hpp:125-128`, `InteractiveViewer.cpp:2488-2501`: `isHoldGateActive()`가 `deep || (autoRefresh && (residency || bufmap))`로 좁혀져 일반 `-i`나 `-m`/`-B` 없는 `-i + a` 실행 중에는 `ProcessMonitor::scan()` 자체가 멈추고 `backupdb`/`restoredb`/`loaddb`·서버 복구 중 일시정지 안전장치가 작동하지 않습니다.
3. **JSON `schema_version: 1` 계약 결함 (`server.state` 문장 문자열 및 `bufmap.dirty` 명칭)**
   - `ProcessMonitor.cpp:499-504`, `JsonReporter.cpp:176-186`, `usage.md:123`: `server.state`가 66자 영문 문장(`"not registered with cub_master (recovering, or master not running)"`)을 반환하며, 최상위 `bufmap`은 `"dirty"`를 쓰는 반면 볼륨별 필드는 `"unflushed_pages"`를 사용해 일관성이 어긋납니다.
4. **no-`vinf` 체인 순환 및 `kMaxChainHops` 절단 시 `skipped_volumes` 누락 (`1d1dd66e` 누락)**
   - `VolumeRepository.cpp:535-538, 574-578`: `next_volid` 순환이나 홉 상한 절단 시 `skipped_`가 비어 있어 JSON `skipped_volumes: []` 및 exit `0`으로 통과합니다.
5. **`RecordInspector::findOverflowOwnerFile()`의 `fileid + 1/2` 휴리스틱 및 32B `HEAP_CHAIN` 오인**
   - `RecordInspector.cpp:549-586` (vs `FileEntry.cpp:60`): `hf.rootPage`(`vpid_sticky_first`)를 무시하고 `fileid + 1/2`만 읽으며 `ln >= 14`만 검사해 32B `HEAP_CHAIN` 레코드를 `HEAP_HDR_STATS`로 오인할 수 있습니다(`ln > 32` 및 `class_oid` 대조 필요).
6. **`storage_ondisk_layout.hpp` 베이스라인 드리프트 및 라이선스/NOTICE(`Copyright 2008`, `LGPL-2.1 §6`) 보완**
   - `storage_ondisk_layout.hpp:1-15, 195, 314-315` vs `NOTICE:12-16, 33-34`, `release.sh:129-145`: ① 베이스라인 `b983c7b3`에서 이미 제거된 `FILE_HEADER::vpid_find_nth_last`/`first_index_find_nth_last`(216B vs 200B)와 `SPAGE_HEADER::need_update_best_hint`가 남아 있음, ② `NOTICE`가 명시한 `Copyright 2008 Search Solution Corporation` 표기가 `storage_ondisk_layout.hpp` 헤더에서 빠짐, ③ static glibc 릴리스 타르볼에 LGPL-2.1 §6 고지/재링크 안내/라이선스 파일이 포함되지 않음.
7. **볼륨·트래커 경계 및 `NULL_LSA` 캐시 처리 미비**
   - `Volume.cpp:201, 325, 504`: 지원 경로와 `refreshHeaderForWrite()`가 `stab_first_page == 0`(페이지 0 헤더 자체를 섹터 테이블로 읽음)을 허용하며, `AboveMax` `maxReasonableStab`이 `nsect_max` 대신 `nsect_total`을 써서 자동 확장 볼륨의 정상 `stab`을 버림.
   - `FileDiscovery.cpp:494-509, 536-539`: `walkTracker()`가 TDE 암호화 플래그(`pflag & 0x3`) 검사를 빠뜨렸고 `ioPageSize()` 대신 `userSize()`로 경계를 잡아야 하며, `isStopped()` 중단 시 잘린 `trkPages_`/`trkLsa_` 프리픽스를 비우지 않음.
   - `FormatUtil.cpp:59-68`: `LsaUtil::headerLsaForCache()`가 `PGBUF_TEMP_LSA`만 거르고 `NULL_LSA`(`-1|-1`)를 유효 캐시 키로 취급함.
8. **`BufferPoolSnapshot` 중복 키 불일치 및 비정규 파일/음수 헤더 미검증**
   - `BufferPoolSnapshot.cpp:48-64, 130-155, 173-176`: `applyToVolumes()`는 중복 `(volid, pageid)`를 병합하지만 `load()`가 정렬만 하고 병합하지 않아 `find()`(드릴다운)와 볼륨 오버레이가 어긋나며, 비정규 파일(`S_ISREG` 아님)은 `nrec` 크기 검증을 건너뛰어 대용량 할당이 가능하고 `h.nbuf`/`h.dirty`/`h.pagesize` 음수 검증이 없음.
9. **`DeepScanner` 무경고 캐시 보호 상실·대형 `prevec` 메모리 및 `FdCache` `EINTR`/inode 검증 누락**
   - `DeepScanner.cpp:138-160, 173-178, 225`: `mmap`/`mincore` 실패 시 경고 없이 `DONTNEED`가 비활성화되고, 전체 볼륨을 한 번에 `mmap`해 멀티 TB 볼륨에서 수 GB `prevec` 할당 및 장시간 stale 스냅샷 문제가 생김.
   - `FdCache.cpp:100-165`: `TerminalGuard`의 `SIGWINCH`(`SA_RESTART` 없음)로 `pread`가 `EINTR`/단축 읽기될 수 있으나 재시도 루프가 없고, 비고정/오버플로 재오픈 시 `fstat`으로 `sameInode()`를 확인하지 않음.
10. **성능·스케일링 3건: `copyShadowToRead()` $O(S \cdot \text{slices})$, `findByVolId()` $O(V)$, `resPrefix` 32비트**
    - `FileRegistry.cpp:264-335`: 150ms 슬라이스마다 `pubLock` 안에서 모든 `FileEntry::sects` 전체를 깊은 복사해 대용량 DB에서 UI 스레드를 길게 블로킹함.
    - `VolumeRepository.cpp:1020-1029`: `findByVolId()` 선형 탐색.
    - `Volume.hpp:51`: `resPrefix`가 `uint32_t`라 16TB 초과 상주 페이지 시 오버플로(`uint64_t` 권장).
11. **TUI 안정성·반응성: `DrilldownOverlay` 보류된 P2 실측 평가 + `TerminalGuard` Ctrl-Z/`SIGWINCH`/소형 터미널/스크롤 버그**
    - `DrilldownOverlay.cpp:623` / `InteractiveViewer.cpp:544-596, 1656`: PR #9에서 보류한 P2는 단순 16KB 1회가 아니라 ① `warmSector` 타임아웃 시 이전 Box 2와 새 Box 3가 섞인 반쪽 프레임, ② 한 프레임 내 동일 페이지 최대 6회 중복 동기 읽기 및 마우스 릴리즈(`m`) 시 2배 재렌더, ③ `PAGE_OVERFLOW`/`findOverflowOwnerFile`의 최대 512페이지 동기 스캔까지 포함함.
    - `TerminalGuard.cpp:75-104`: `SIGTSTP`/`SIGCONT`(Ctrl-Z) 미처리로 일시정지 시 마우스 트래킹·숨겨진 커서가 셸에 남음.
    - `InteractiveViewer.cpp:1510`, `HelpPager.cpp:234`: `readEscapeBytes()`가 `SIGWINCH` `EINTR` 시 탈출 시퀀스를 끊어 뒷글자(`[A`)가 단축키로 오실행됨.
    - `GridWindow.cpp:62-145`, `FileListOverlay.cpp:175-186`, `DrilldownOverlay.cpp:587-609`: `36x17` 이하 소형 터미널에서 상태줄 침범, `drawInfoBox()`의 `" +"` 자기 절단 및 196바이트 UTF-8/ANSI 절단, `pageGrid_.clamp()` 순서 어긋남 및 `[`/`]` 셀 범위 이탈.
12. **`DiskIoMonitor` 컨테이너·비블록 FS `/proc/<pid>/io` 중단 및 `hasServerIo()` `0.0 MB/s` 오표기**
    - `DiskIoMonitor.hpp:47`, `DiskIoMonitor.cpp:58-123, 218-313`: overlayfs/컨테이너에서 블록 장치 해석이 실패하면 `/proc/<serverPid>/io` 수집까지 함께 중단되며, 새 PID 감지 첫 틱에서 `hasDelta_`를 재사용해 `0.0 MB/s`를 허위 표시함.
13. **CLI 옵션 경계: `-w 1..9` 비단조 80열 리셋 및 `-o ""` / `-B ""` 무경고 무시**
    - `Options.cpp:137-162, 274-305`: `-w 9`는 80열, `-w 10`은 8열로 동작하는 비단조 동작 및 빈 문자열 `-o ""` 시 exit 0 + stdout 출력(실측 확인).
14. **빌드·CI·테스트 갭: `update-headers.sh` annotated tag 미해제, CI 권한/출력 주입, `build_standalone.sh` 공백/로그, 회귀 테스트 부재**
    - `update-headers.sh:129`: `refs/tags/$WANT_REF^{}`를 함께 조회하지 않아 annotated tag(`v10.2.19` 등)가 커밋 SHA로 풀리지 않음.
    - `.github/workflows/cub_volmap-release.yml` (및 `cub_volmap/tools/ci/` 사본): `pull_request` `build` 잡까지 `contents: write` 부여, `$GITHUB_OUTPUT`에 검증 전 `INPUT_VERSION` 직접 기록, `release.sh:65`의 `grep -Eq`가 줄바꿈 포함 멀티라인 입력을 통과시킴(실측 확인).
    - `build_standalone.sh:34-44, 157` / `smoke-test.sh:41-50`: 경로 공백 시 링크 실패(실측 확인), `glibc-static` 부재 시 실패 로그가 `$LOG`에 남아 `SHOW_WARNINGS=1`이 실패할 수 있음.
    - `tools/check-*.sh` 회귀 스크립트 삭제로 PR #6 핵심 회귀 검증(`-V`/`--warn-idle` exit 1, `_lgat` 오탐 방어, `<=11.0` 서버 상태 등)이 CI에서 빠짐.

---

## 5. P3 — 경미 / 문서 / 위생 (5건)

1. **문서 보강**: `cub_volmap/README.md:46`·`docs/usage.md:60, 283, 354`의 `cub_top` 안내에 미병합 PR #7([CUBRID/cubrid-contrib#7](https://github.com/CUBRID/cubrid-contrib/pull/7)) 상태 명시; PR #6 합의 사항(S1/S2 시나리오, 모드별 읽기 I/O 표, `checkdb`/`spacedb`/`diagdb` 비교표, `--bufmap` DWB 한계)의 문서 반영 및 `usage.md:278`의 `(재배치 대상 선정)` 표현 정리.
2. **경미한 표기/컴파일 경고**: `RecordInspector.cpp:1289`·`BatchReporter.cpp:391`의 음수 `storage_format` / `format 2`(bestspace map) `(OOS)` 표기; `FileDiscovery.cpp:77, 233`의 `<=11.4` `FILE_UNKNOWN_TYPE (13)` 허용; `RecordInspector.cpp:1626` `g++ -O1` `-Wformat-truncation` 경고(`char buf[512]`).
3. **릴리스·테스트 훅 위생**: `release.sh:33, 132, 150-165`에서 `SRC=` 사용 시에도 벤더링 `HEADER_SOURCE.txt` 기반 노트 작성; `VolmapApp.cpp:354-369`의 `VOLMAP_REFRESH_LOOPS` 디버그 훅이 상용 빌드에 상시 포함됨.
4. **방어적 검사·메시지**: `FileDiscovery.cpp:1441-1451` 느린 경로 `PAGE_FTAB` 검사; `VolumeRepository.cpp:385, 447, 696, 945`의 `"vinf entry"`/`"vol 0 not found"` 메시지 정확도 및 `scanTempDir` 삭제된 디렉터리 처리.
5. **모니터/TUI 마이너**: `ProcessMonitor.cpp:74-126` `/proc/uptime` 읽기 순서·컨테이너 netns `NSpid` 분기; `FormatUtil.cpp:209-227` NFD/반각 폭 휴리스틱 및 `TerminalGuard.cpp:240` `strlen(rtitle)`; `InteractiveViewer.cpp:2920-2946` 연속 입력 시 자동 새로고침 지연; `WorkerPool::stop()`의 `resetShadowWrites()`.

---

## 6. 정상 검증 확인 (Verified OK)

- **엔진 온디스크 정확성**: `FILEIO_PAGE_RESERVED`(32B), `FILEIO_PAGE_WATERMARK`(8B), `DISK_VOLUME_HEADER`(136B, `10.1` 및 `10.2~11.3` -8B 시프트, `11.4+`), `FILE_EXTENSIBLE_DATA`/`FILE_PARTIAL_SECTOR`/`FILE_TRACK_ITEM`(16B), `SPAGE_HEADER`(32B)/`SPAGE_SLOT`(4B), `OOS_RECORD_HEADER`(32B), `HEAP_HDR_STATS`/`HEAP_CHAIN` +16B `next_vpid`, `LOG_HEADER` `is_shutdown` 오프셋(`rel + 24`)이 모두 `v10.1`~`develop` 실소스와 일치함.
- **벤더링 헤더**: `third_party/cubrid_headers/` 16개 업스트림 헤더가 기준 커밋 `b983c7b38676`과 바이트 단위 일치하며 `stub/sha1.h`(20B)도 `develop`과 일치함.
- **PR #9 Greptile 수정 확인**: `f489e715`(심볼릭/하드링크 `/dev/null`/FIFO 포함 기본 보호), `6821a3b1`(`readSectorTable` `stab_npages` 하한 및 롤백), `56c5b559`(`sys_lastpage` 64비트 검증), `e4183591`(CI 워크플로 양 파일 동일 및 inline `${{ }}` 제거), `0be1cbad`(배치 스윕 순서 및 중단 안전성) 정상 확인.
- **동시성·메모리**: `WorkerPool` 뮤텍스(`aMx_`/`bMx_`/`pubMx_`) 비중첩으로 데드락 위험 없음, `TerminalGuard` `onFatalSignal`의 async-signal-safe 터미널 복원 확인, 장시간 자동 새로고침 시 unbounded 증가 없음, `FormatUtil::jsonEscape` 제어문자·따옴표·역슬래시·UTF-8 검증 정상(실측 확인).
- **퍼징 무결함**: ASan+UBSan+LSan 환경에서 절단 볼륨, 손상 헤더, 순환 체인, 가짜 구/신버전, 깨진 `FILE_EXTENSIBLE_DATA`/`SPAGE_HEADER`, 특수문자 경로, 깨진 `CBCBMAP1` 등 **121건 전수 크래시/누수/UB 없음**.
