# Re-Review Report: `CUBRID/cubrid-contrib#9` (`cub_volmap`, CBRD-27518)

- **Review Target**: [CUBRID/cubrid-contrib#9](https://github.com/CUBRID/cubrid-contrib/pull/9) (`[CBRD-27518] Volume file mapping viewer utility`, author `hiclass`)
- **Pinned Comparison**:
  - Repository: `CUBRID/cubrid-contrib`
  - Base / Merge-base SHA: `79af716ed407c5f6aa6b4d82cf10f364964f0cef` (`main`)
  - Head SHA: `453c4909e7273299a9dcbb376bf6b845ebb1ebd5` (`cub_volmap`)
  - Prior Reviewed Head SHA: `0be1cbad8a797654c4442febb82e84f0bc848b89` (112 files changed since prior review: `+19,012 / -1,977`)
  - Reference Engine `develop` SHA: `1a438515fc1c2e40671256cb79288aa5cd263b5b` (`/home/vimkim/gh/cb/develop`)
  - Vendored Header Baseline SHA: `2c4acd1ba214fa4884830804b74f8d9571d23086`
  - Snapshot Time: `2026-12-29T21:28:09+09:00`
- **Verdict**: `changes-required` (`0 P0` / `0 P1` / `5 P2` / `16 P3` non-blocking notes)
- **Follow-up Review Required**: `yes` — all 5 confirmed `P2` defects (catalog 64-bit `TOT_OBJS64` offset on CUBRID 11.5, stale `fileIdx` reuse in `writeUnreservedSects_`, unguarded `fork()` -> `kill(-1, SIGKILL)` in `repro_damaged_states.cpp`, mixed/negative `storage_format` handling, and unresolved P2-4/P2-7 chain-cycle / `stab_first_page` bounds) must be fixed and re-verified before merge.

---

## 1. Executive Summary & Prior-Review Resolution

All **12 prior `P1` blockers** (`P1-1`..`P1-12`) from the `0be1cbad8a79` review and all **4 merge blockers** (`mhoh3963` #1..#4) are fixed and verified at head `453c4909e7273299a9dcbb376bf6b845ebb1ebd5`. Notably:
- `-o`/`--output-file` was removed (`16e50a2`), and static + `check-readonly.sh` inspection confirms zero write-capable file operations in `cub_volmap/src/`.
- CUBRID 11.5 `storage_format` 0–4 support (`FILE_INTERNAL_LOB`, 64-bit `OOS_RECORD_HEADER`, 8-chunk LZ4 units, format 2 bestspace map), `file_sector_not_reserved`, relocated copy isolation, `ProcessMonitor` utility/lock/FD/NSpid matching, `DiskIoMonitor` transient error recovery, `WorkerPool` progressive `commitPending` barrier invalidation, and `clang` + `LLVM 22.1.8` + `musl 1.2.6` static release packaging with full `LICENSES/` + `NOTICE` compliance are all cleanly implemented.
- Offline test coverage was substantially strengthened (`tools/check-*.sh`, `tools/tests/check-repros.sh` passing under `CXX=clang++` ASan+UBSan+Valgrind+TSan).

However, **5 deduplicated `P2` defects** were confirmed by source audit and coordinator replay against the pinned `453c4909e727` implementation.

### Prior Finding Resolution Matrix (`0be1cbad8a79` -> `453c4909e727`)

| Prior ID | Summary | Status | Resolution Evidence / Residual |
|---|---|---|---|
| **P1-1 & `mhoh3963` #4** | `-o` output guard bypass / TDE keys overwrite | **Resolved** | `-o` removed (`16e50a2`); `cub_volmap/src/` has 0 write-capable calls (`tools/check-readonly.sh` PASS). |
| **P1-2** | `PAGE_HEAP` slot 0 & format 2 bestspace dead miscount | **Resolved** | `RecordInspector.cpp:1595-1679` (`tools/check-heap-slots.sh` PASS). |
| **P1-3** | `PAGE_HEAP` slot 0 `[OOS]` mislabeling | **Resolved** | `RecordInspector.cpp:1622-1659, 2052-2078, 2251-2272` (`tools/check-heap-slots.sh` PASS). |
| **P1-4** | `_lgat` release validation, `verKey` overflow, fallback downgrade | **Resolved** | `DatabaseConfig.cpp:702-817`, `VolumeLayout.cpp:46-112`, `VolumeRepository.cpp:493-496, 638-641` (`tools/check-version-detect.sh` PASS). |
| **P1-5** | `v10.0` misclassified as `V114Plus`, `BelowMin` `stabTrusted` | **Resolved** *(P3 residual)* | `VolumeLayout.cpp:200-207, 280-284`, `Volume.cpp:515-587` (`tools/check-version-detect.sh` PASS; `Volume.cpp:341` `rawType` noted in P3). |
| **P1-6** | `walkExtdata`/`walkTracker`/`syncVolumeList` cache invalidation | **Resolved** | `FileDiscovery.cpp:245-315, 668-756, 1261-1262, 1764-1788` (`repro_p1_6.cpp` PASS). |
| **P1-7** | `rescanLiveVolumes` partial chain `skipped_` / `chainNotes_` | **Resolved** | `VolumeRepository.cpp:972-1161` unified `walkNoVinfChain()` (`repro_p1_7.cpp` PASS). |
| **P1-8** | VFID reuse `tracked` inheritance on `walkTracker` cache hit | **Resolved** | `FileDiscovery.cpp:2001-2021` (`repro_p1_8.cpp` PASS). |
| **P1-9** | `WorkerPool` progressive `commitPending` vs list barrier race | **Resolved** | `WorkerPool.cpp:178-199, 247-256` (`repro_p1_9_tsan.cpp` TSan PASS). |
| **P1-10** | `ProcessMonitor::isValueOption()` utility option table | **Resolved** | `ProcessMonitor.cpp:341-443, 690-709` (`tools/check-proc-monitor.sh` 12/12 PASS). |
| **P1-11** | `ProcessMonitor` bare `dbName` collision / `F_GETLK` / FD inode | **Resolved** | `ProcessMonitor.cpp:54-79, 718-784` (`tools/check-proc-monitor.sh` PASS). |
| **P1-12** | `DiskIoMonitor::sample()` `busy_` latch & transient `fopen` retry | **Resolved** | `DiskIoMonitor.cpp:154-232, 326-341` (`tools/check-diskio.sh` PASS). |
| **`mhoh3963` #1** | CUBRID 11.5 `storage_format` 3/4 support & `>4` handling | **Resolved** *(new P2 edge gaps)* | `storage_ondisk_layout.hpp`, `CubridHeaders.hpp`, `RecordInspector.cpp`, `update-headers.sh --check`; see **F-4**. |
| **`mhoh3963` #2** | `file_sector_not_reserved` finding | **Resolved** *(new P2 edge gap)* | `FileDiscovery.cpp:128-142`, `DiagnosticsEngine.cpp:420-478`; see **F-2**. |
| **`mhoh3963` #3** | Relocated `_vinf`/copy isolation | **Resolved** *(P3 residuals)* | `DatabaseConfig.cpp:478-493`, `VolumeRepository.cpp:956-1163`; see P3 `SS-6`, `TUI-4`. |
| **P2-1** | Clearing `alloc[]`/`pagebm[]` on skipped volumes | **Resolved** | `FileDiscovery.cpp:1730-1739, 2076-2085`. |
| **P2-2** | Interactive `-i` hold gate scope | **Resolved by design** | `proc_.scan()` now runs unconditionally (`InteractiveViewer.cpp:2558, 2597-2639`) and warns visibly; auto-pause remains scoped to `deep \|\| (autoRefresh && (residency \|\| bufmap))`. |
| **P2-3** | JSON `schema_version: 1` (`server.state`, `unflushed_pages`) | **Resolved** | `ProcessMonitor.cpp:951-967`, `JsonReporter.cpp:190, 202`, `docs/usage.md:309, 326-336`. |
| **P2-4** | no-`_vinf` chain cycle & `kMaxChainHops` in `skipped_` | **Unresolved** | `VolumeRepository.cpp:1001-1009, 1051-1055`; promoted to **F-5a**. |
| **P2-5** | `findOverflowOwnerFile()` `rootPage` & `HEAP_HDR_STATS` | **Resolved** | `RecordInspector.cpp:544-586` (`tools/check-heap-slots.sh` PASS). |
| **P2-6** | `storage_ondisk_layout.hpp` drift + `Copyright 2008` + licenses | **Resolved** | `storage_ondisk_layout.hpp:2`, 16/16 headers match `2c4acd1ba214`; `LICENSES/{llvm-LICENSE.TXT,musl-COPYRIGHT}` & `NOTICE` verified. |
| **P2-7** | `Volume` `stab_first_page==0` / `nsect_max`; `walkTracker` `isStopped` | **Partially Resolved** | TDE/`userSize`/`NULL_LSA` fixed; `Volume.cpp:201, 343, 525-526` remains (**F-5b**); `walkTracker` `isStopped` noted in P3. |
| **P2-8** | `BufferPoolSnapshot` dedup, `S_ISREG`, negative header | **Resolved** | `BufferPoolSnapshot.cpp:89-96, 115, 169-185`. |
| **P2-9** | `DeepScanner` 256MB window/mincore, `FdCache` `EINTR`/`sameInode` | **Resolved** | `DeepScanner.cpp:139-306`, `FdCache.cpp:28-199`. |
| **P2-10** | `copyShadowToRead()` incremental, `resPrefix` 64-bit, `findByVolId` | **Partially Resolved** | Incremental shadow copy & 64-bit `resSectPrefix` fixed (`FileRegistry.cpp:341-470`, `Volume.hpp:51-127`); `findByVolId` linear scan noted in P3. |
| **P2-11** | `DrilldownOverlay` async read, `TerminalGuard` signals, layout | **Partially Resolved** | Async read + `TerminalGuard` signals + `InteractiveViewer` `EINTR` fixed; remaining `HelpPager`/UI items noted in P3 (`TUI-1`). |
| **P2-12** | `DiskIoMonitor` overlayfs `/proc/<pid>/io` & PID change | **Resolved** | `DiskIoMonitor.cpp:234-412` (`tools/check-diskio.sh` PASS). |
| **P2-13** | `-w` monotonicity, empty strings, unknown option hint | **Resolved** *(P3 residual)* | `-w` monotonic, `-B ""` rejected, unknown hint fixed (`Options.cpp:144-169, 316-322, 378-386`); `--temp-path=""` noted in P3. |
| **P2-14** | CI perms, multiline version, annotated tags, `build_standalone.sh` | **Partially Resolved** | Permissions, regex+CR/LF guard, `update-headers.sh` `^{}`, `sh_quote` fixed; static fallback log leak & PR CI tests noted in P3. |
| **P3-1..5** | Docs, `(OOS)` label, `-Wformat-truncation`, `release.sh`, monitor | **Partially Resolved** | Docs & `-Wformat-truncation` fixed; minor items carried as P3 notes below. |

---

## 2. Confirmed Findings (Coordinator-Replayed)

### F-1 [P2] `RecordInspector::describeCatalogSlot()` always prints `objects 0` on CUBRID 11.5 (`CATALOG_CLS_INFO_TOT_OBJS64_OFF`)
- **Location**: [`cub_volmap/src/storage/RecordInspector.cpp:1066-1072`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/RecordInspector.cpp#L1066-L1072) (`RecordInspector::describeCatalogSlot`)
- **Precondition**: Inspecting any `PAGE_CATALOG` class-info slot (`kind == 1`) on any CUBRID 11.5 database (storage formats `1..4`, post-`519cc1a432` CBRD-27140).
- **Violated Invariant**: Displayed object count in `PAGE_CATALOG` class-info slots must reflect the on-disk `ci_tot_objects` count.
- **Root Cause**: In CUBRID 11.5 (`/home/vimkim/gh/cb/develop/src/storage/system_catalog.c:141-145, 550-554`), `catalog_put_class_info_to_record()` writes `0` to legacy 32-bit `CATALOG_CLS_INFO_TOT_OBJS_OFF` (offset `+16`) and stores the 64-bit count at `CATALOG_CLS_INFO_TOT_OBJS64_OFF` (offset `+32`). `RecordInspector.cpp:1068-1070` still reads only `beInt(rec + 16)`. Because `CATALOG_CLS_INFO_TOT_OBJS_OFF` was not removed upstream, `mirrored-defs.txt` did not flag the move.
- **Coordinator Replay** (`/tmp/cbrd-27518-review-453c4909/repros/repro_f1_f2.cpp`, evidence `/tmp/cbrd-27518-review-453c4909/evidence/replay_f1_f2.txt`, exit 0):
  - Synthetic 11.5 `PAGE_CATALOG` class-info slot with `TOT_OBJS_OFF (+16) = 0` and `TOT_OBJS64_OFF (+32) = 12345`:
  - Actual output: `F1 describeSlot(cat 128, slot 2): OID 0|128|2  class info of t_f1_test  pages 77, objects 0  len 56B  off 256B` (expected `objects 12345`).
- **Suggested Fix**: Add a `beInt64()` helper (`__builtin_bswap64`), read `int64_t objs64 = beInt64(rec + 32)` and fall back to `beInt(rec + 16)` when `objs64 == 0` (offset `32..39` was zero-filled in `10.1..11.4`), format as `%lld`, and add `CATALOG_CLS_INFO_TOT_OBJS64_OFF` to `tools/mirrored-defs.txt`.

### F-2 [P2] Stale `fileIdx` in `writeUnreservedSects_` on slot reuse during `refresh()` blames an innocent new file for `file_sector_not_reserved`
- **Location**: [`cub_volmap/src/storage/FileDiscovery.cpp:128-142, 1823-1827, 2058`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/FileDiscovery.cpp#L128-L142), [`cub_volmap/src/analysis/DiagnosticsEngine.cpp:427-465`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/analysis/DiagnosticsEngine.cpp#L427-L465) (`FileDiscovery::recordUnreservedSector`, `FileDiscovery::refresh`, `DiagnosticsEngine::evaluate`)
- **Precondition**: During `FileDiscovery::refresh()`, file `A` at slot `fi` claims a sector with `stab[sid] == 0` (`recordUnreservedSector(..., fi)`), ends with `sectorsSeen == 0` and is invalidated (`invalidateFile(fi)` -> `files_.writeInvalidate(fi)` pushes `fi` onto `freeList`), and the delta probe in the same `refresh()` allocates slot `fi` to a new live file `B`.
- **Violated Invariant**: `UnreservedSectorClaim` must identify the claiming file's identity rather than a bare `FileRegistry` slot index that can be reassigned within the same refresh pass.
- **Root Cause**: `UnreservedSectorClaim` (`DiagnosticsEngine.hpp:37-42`) stores `{volid, sectid, fileIdx}` with no `VFID`, and `invalidateFile(fi)` does not purge `fi` from `writeUnreservedSects_`. When `B` reuses `fi` with `sectorsSeen > 0`, `DiagnosticsEngine::evaluate()` bypasses `fe.isTombstone() || fe.sectorsSeen == 0` and reports `file_sector_not_reserved` blaming `B`'s `vfid`.
- **Coordinator Replay** (`/tmp/cbrd-27518-review-453c4909/repros/repro_f1_f2.cpp`, evidence `/tmp/cbrd-27518-review-453c4909/evidence/replay_f1_f2.txt`, exit 0):
  - Initial: `F2 initial files=1, file[0].vfid=0|192`.
  - After clearing `stab[2]=0`, rewriting `0|192` to claim sector 2, and creating `0|64` on sector 1:
  - Actual output: `F2 post-refresh files=2, file[0].vfid=0|64, unres=2, findings=3` with `finding kind=file_sector_not_reserved json={"finding": "file_sector_not_reserved", "count": 1, "first_volid": 0, "first_sectid": 2, "first_vfid": "0|64"}` (blaming innocent `0|64` for `0|192`'s unreserved sector 2).
- **Suggested Fix**: Store `VFID vfid` in `UnreservedSectorClaim` and verify `fe.vfid == u.vfid` in `DiagnosticsEngine::evaluate()`, and/or remove `fileIdx == fi` entries from `writeUnreservedSects_` in `invalidateFile(fi)`.

### F-3 [P2] Unguarded `fork()` failure in `repro_damaged_states.cpp` calls `kill(-1, SIGKILL)`
- **Location**: [`cub_volmap/tools/tests/repro_damaged_states.cpp:555-575`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/tools/tests/repro_damaged_states.cpp#L555-L575) (`caseExec`) — also flagged by Greptile as an unresolved P2 review thread.
- **Precondition**: Running `repro_damaged_states` (via `tools/tests/check-repros.sh`) when `fork()` fails (`EAGAIN`/`ENOMEM`, e.g., `RLIMIT_NPROC` or cgroup `pids.max` limit).
- **Violated Invariant**: `kill(pid, SIGKILL)` must never be called with `pid <= 0` (`pid == -1` signals every process the user has permission to kill).
- **Root Cause**: `const pid_t p = ::fork ();` only checks `if (p == 0)`. On `p == -1`, the parent closes neither pipe end, polls `ProcessMonitor::scan` 100 times, and calls `::kill (p, SIGKILL)` at line 574 with `p == -1`.
- **Coordinator Replay** (`/tmp/cbrd-27518-review-453c4909/repros/wrap_fork_kill.c` linked with `-Wl,--wrap=fork -Wl,--wrap=kill` against `repro_damaged_states.cpp`; never executed real `kill(-1, SIGKILL)`; evidence `/tmp/cbrd-27518-review-453c4909/evidence/replays.txt`):
  - Command: `"$R/repro_f3_wrap"` (where `__wrap_fork` returns `-1` with `errno=EAGAIN` and `__wrap_kill` logs `(pid, sig)` and `_exit(42)`).
  - Actual output: `WRAP: fork() returning -1 (EAGAIN)` ... `INTERCEPTED kill(pid=-1, sig=9)`, exit `42`.
- **Suggested Fix**: Add `CHECK (p > 0);` immediately after the `if (p == 0)` child block, and close unused pipe FDs (`go[1]` in child, `go[0]` in parent).

### F-4 [P2] Storage-format boundary gaps: mixed `<=4` + `>4` volumes emit false `unknown_owner_sectors` (exit 2) and negative `storage_format < 0` passes silently (exit 0)
- **Location**: [`cub_volmap/src/analysis/DiagnosticsEngine.cpp:200-263, 491-505`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/analysis/DiagnosticsEngine.cpp#L200-L263), [`cub_volmap/src/storage/Volume.hpp:245`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/Volume.hpp#L245), [`cub_volmap/src/storage/RecordInspector.cpp:1833`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/RecordInspector.cpp#L1833)
- **Precondition**:
  - **(a)** Mixed-format DB where vol 0 has `storage_format = 5` (`> 4`) and vol 1 has `storage_format = 4` (`<= 4`), with a file header on vol 0 (`FILE_TYPE = 15`) owning a reserved sector on vol 1 (or vice versa for `stale_file_entry`).
  - **(b)** A `V114Plus` volume with corrupt/negative `storage_format` (`< 0`, e.g., `-1`).
- **Violated Invariant**: Any `storage_format` outside `[0, 4]` must be flagged as unsupported (`storage_format_unsupported`, exit 3) and must not produce false integrity corruption findings (`exit 2`) on sibling volumes (per commit `134dd25`).
- **Coordinator Replay** (`/tmp/cbrd-27518-review-453c4909/repros/repro_f4_f5_gen.cpp` + `/tmp/cbrd-27518-review-453c4909/cub_volmap_dev`; evidence `/tmp/cbrd-27518-review-453c4909/evidence/replays.txt`):
  - **(a)** `cub_volmap_dev --check --format=json .../f4a/db_vinf` -> exited **`2`** with `"findings": [{"finding": "unknown_owner_sectors", "volid": 1, "count": 1, "first_sectid": 1}]`.
  - **(b)** `cub_volmap_dev --check --format=json .../f4b/db_vinf` -> exited **`0`** with `"storage_format": -1, "findings": [], "notes": []`.
- **Suggested Fix**:
  - In `DiagnosticsEngine::evaluate()`, compute `bool unknownFormat` across all volumes before the per-volume loop and suppress `unknown_owner_sectors` and `stale_file_entry` (not only `duplicate_sector_owner`) when `unknownFormat` is true.
  - In `Volume::isUnsupportedStorageFormat()`, check `storageFormat_ < 0 || storageFormat_ > kMaxSupportedStorageFormat`, and clamp `< 0` in `effectiveStorageFormat()`.

### F-5 [P2] Unresolved prior P2-4 & P2-7 volume-chain and header-bounds defects
- **Location**: [`cub_volmap/src/storage/VolumeRepository.cpp:1001-1009, 1051-1055`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/VolumeRepository.cpp#L1001-L1009), [`cub_volmap/src/storage/Volume.cpp:201, 343, 525-526`](https://github.com/CUBRID/cubrid-contrib/blob/453c4909e7273299a9dcbb376bf6b845ebb1ebd5/cub_volmap/src/storage/Volume.cpp#L201)
- **Precondition**:
  - **(a)** No-`_vinf` direct volume open where `next_volid` forms a cycle (e.g., `vol 0 -> vol 0`) or exceeds `kMaxChainHops`.
  - **(b1)** Corrupted volume header with `stab_first_page == 0` (and `sys_lastpage == stab_npages - 1`); **(b2)** `AboveMax` (`12.0.0`) auto-extending 4KB-page volume with `nsect_total = 100`, `nsect_max = 1,000,000`, `stab_npages = 31`.
- **Violated Invariant**: (a) Cyclic/truncated chains must record a `SkippedVolume` so `--check` does not exit `0` silently; (b) `stab_first_page` cannot overlap page 0 (`>= 1`), and `AboveMax` `maxReasonableStab` must bound against `nsect_max` rather than `nsect_total`.
- **Coordinator Replay** (`/tmp/cbrd-27518-review-453c4909/cub_volmap_dev`; evidence `/tmp/cbrd-27518-review-453c4909/evidence/replays.txt`):
  - **(a)** `cub_volmap_dev --check --format=json .../f5a/db` -> exited **`0`** with `"skipped_volumes": [], "chain_notes": [], "findings": []`.
  - **(b1)** `cub_volmap_dev --format=json .../f5b1/db` -> exited **`0`** with `"stab_trusted": true, "sectors_total": 2, "sectors_reserved": 2` (page 0 header bytes read as sector table).
  - **(b2)** `cub_volmap_dev --format=json .../f5b2/db_vinf` -> `"stab_trusted": false, "sectors_reserved": null` despite valid `stab_npages = 31` for `nsect_max = 1,000,000`.
- **Suggested Fix**: Record `SkippedVolume` (`SkipCause::Damaged` on cycle, `SkipCause::Unreadable` on `kMaxChainHops`) + `appendChainNoteUnique()` in `walkNoVinfChain()`; reject `vhdr->stab_first_page <= 0` at `Volume.cpp:201, 343, 526`; compute `maxReasonableStab` using `std::max(nsectTotal_, validNsectMax)` at `Volume.cpp:525`.

---

## 3. Non-Blocking Minor Findings (`P3`)

1. **`SS-4` (`FileDiscovery.cpp:640-643, 695-698, 739-742`)**: `walkTracker()` returns `-1` on `isStopped()` without calling `invalidateTrackerCache()`, leaving a truncated `trkPages_`/`trkLsa_` prefix (currently masked by `WorkerPool::refreshAndPublish()`'s `resetShadowWrites()`, so non-blocking today).
2. **`TUI-1` (residual P2-11 polish)**: `HelpPager.cpp:273, 283, 335, 341, 360` lacks `EINTR` retry; `pageGrid_.clamp()` runs in `drawPageBox()` 1 frame after `updateDrilldownPanels()` (`InteractiveViewer.cpp:579, 596`); `keyPanelPageStep()` (`[`/`]`, `2158-2189`) resets `ovSectOff_ = 0` and can leave the cell's page range; `DrilldownOverlay::drawInfoBox()` (`587-609`) hard-slices at 196 bytes before `DisplayWidth::clip()`; overlays overlap bottom status rows on `scrRows <= 19` (`DrilldownOverlay`) / `<= 15` (`FileListOverlay`).
3. **`CF-2` (`tools/build_standalone.sh:225-245`)**: Appends discarded `-static` link failure output to `$LOG` before dynamic fallback, risking false `SHOW_WARNINGS=1` failures on hosts without `glibc-static`.
4. **`CF-3` (`.github/workflows/cub_volmap-release.yml` & `cub_volmap/tools/ci/cub_volmap-release.yml`)**: Zero-DB offline checks (`check-readonly.sh`, `check-heap-slots.sh`, `check-version-detect.sh`, `check-proc-monitor.sh`, `check-diskio.sh`, `tests/check-update-headers.sh`, `tests/check-repros.sh`) are not yet wired into PR CI `jobs.build`.
5. **`OD-5` (`CubridHeaders.hpp:79-81`, `RecordInspector.cpp:1991, 2198`)**: `fileTypeLimitForFormat(0)` allows raw type `13` (`FILE_OOS`, which was `FILE_UNKNOWN_TYPE` in `10.1..11.4`); format `3` `FILE_INTERNAL_LOB` chunks print `"OOS chunk #N"` because `isInternalLob` is gated on `hasInternalLobUnits()` (`>= 4`).
6. **`OD-6` (`RecordInspector.cpp:1087, 1833-1838, 2160-2246`, `Volume.cpp:341-345`)**: `describeVolumeHeader()` prints `"fmt %d(OOS)"` for any `storage_format != 0`; `describeCatalogSlot()` fallback uses `kCatalogDiskAttrSize` (`88`) instead of `80` (`10.1..11.3`); `describeSlotShort()` omits damaged-OOS hint; `Volume.cpp:341` supported path omits `rawType` `0..1` check.
7. **`SS-5` (`VolumeRepository.cpp:1220-1242`)**: `findByVolId()` remains $O(V)$ linear scan.
8. **`SS-6` (`VolumeRepository.cpp:125, 141`, `DatabaseConfig.cpp:478-493`)**: `dryWalkReachesTarget()` does not OR caller's `relocated_` from a 2nd volume; file symlinks to a relocated copy fail closed rather than resolving sibling volumes beside the symlink target.
9. **`TUI-2` (`InteractiveViewer.cpp:373-393`)**: `syncFileView()` reads `files_[kfi].vfid` using a pre-refresh `fileIdx` after `commitShadow()` swap (can jump to a recycled slot's new VFID).
10. **`TUI-3` (`ProcessMonitor.cpp:662-664, 711-715`)**: Caching `EACCES`-denied non-`cub*` `readCmdline()` clears `procRestricted` on tick 2+.
11. **`TUI-4` (`ProcessMonitor.cpp:790-817`)**: When the original DB has a running `cub_server`, a standalone (`-S`) utility on a relocated copy with the same DB name can be attributed to the original DB.
12. **`TUI-5` (`InteractiveViewer.cpp:2650, 2983`, `ProcessMonitor.cpp:191-211, 382`, `TerminalGuard.cpp:249`, `WorkerPool.cpp:693-756`)**: Fallback non-worker scan omits `IoThrottle`; `/proc/uptime` read order; `strlen(rtitle)`; `copydb` `--lobfile-base-path` alias; auto-refresh starvation on continuous input; `WorkerPool::stop()` shadow cleanup.
13. **`CF-4` (`Options.cpp:360-362`)**: `--temp-path=""` is silently ignored instead of exiting `1`.
14. **`CF-5` (`tools/release.sh:215-227`)**: `RELEASE_NOTES` still cites vendored `HEADER_SOURCE.txt` when `SRC=` is used.
15. **`CF-6` (`VolmapApp.cpp:204-219`)**: `VOLMAP_REFRESH_LOOPS`/`VOLMAP_REFRESH_SLEEP` hooks compile unconditionally into release binaries.
16. **Minor test/doc nits**: `tools/tests/repro_p1_12.cpp:12` has `if (!dm.state() == 1)` (`-Wlogical-not-parentheses` under `clang++`); `cub_volmap/docs/usage.md:350` retains `(재배치 대상 선정)`.

---

## 4. Safety Facts, Shared Challenges & Cleared Risks

### Shared Challenge A (Relocated DB Copy Isolation — `storage-state` & `tui-concurrency-monitor` independent convergence)
- Both reviewers independently confirmed (Evidence Level 1) that startup and `rescanLiveVolumes()` isolate permanent volumes, `_lgat`, `temp_volume_path`, and `cub_server` attribution (`F_GETLK` + `/proc/<pid>/fd` `(st_dev, st_ino)` + `NSpid` `/proc/<pid>/net/unix` + `(pid, starttime, comm)` `exec` cache) to the relocated copy's directory, preventing an offline copy from reading original volumes or attributing the original `cub_server`. Only two non-blocking edge cases remain (`SS-6` and `TUI-4` above).

### Shared Challenge B (Storage Formats `0..4` & `>4` — `ondisk-inspector` & `storage-state` independent convergence)
- Both reviewers independently confirmed byte-accurate on-disk structs across formats `0..4` (`100` definitions in `mirrored-defs.txt`, `0` drift vs `cb/develop` `1a438515fc`), safe damaged-OOS bounds (`4fe2a3a`), and pre-11.4 isolation (`storageFormat_ = 0`). Both independently identified **F-4a** (mixed `<=4` + `>4` emitting false `unknown_owner_sectors` exit 2) and **F-4b** (`storage_format < 0` not rejected).

### Cleared Risks
- Read-only guarantee (`0` write calls in `cub_volmap/src/`), `BatchReporter` lane width & UTF-8 `Frame::fit` & untrusted-table totals exclusion, `IoThrottle` busy-rate cap (`0a27282`), `NI-5` refresh short-circuit (`statfs` local FS whitelist, pre-read signature, racy mtime guard), `WorkerPool` non-nested mutex locking (`aMx_`/`bMx_`/`pubMx_`), `LICENSES/` + `NOTICE` compliance for `clang`/`LLVM 22.1.8`/`musl 1.2.6`, and workflow parity (`.github/workflows/cub_volmap-release.yml` vs `cub_volmap/tools/ci/cub_volmap-release.yml`, 0 diff).

---

## 5. Coverage, Verification Runs & Unverified Limits

See `coverage.md` (run dir) for the full path/check matrix. Coordinator checks executed against pinned `453c4909e727`:

| Check | Result | Notes / Evidence |
|---|---|---|
| `tools/build_standalone.sh` | **PASS (exit 0)** | Fully static x86-64 ELF (`/tmp/cbrd-27518-review-453c4909/cub_volmap_dev`). |
| `tools/check-build-warnings.sh` | **PASS (exit 0)** | `dev-g++` 0 warnings; `release-clang++` (musl+LLVM 22.1.8) 0 warnings. |
| `tools/check-mirrored-defs.sh` | **PASS (exit 0)** | `100 definitions listed, no copy missing`. |
| `SRC=/home/vimkim/gh/cb/develop tools/update-headers.sh --check` | **exit 4 (warning)** | `storage format: upstream=4 max_supported=4`, 0 listed definitions differ. |
| `tools/tests/check-update-headers.sh /home/vimkim/gh/cb/develop` | **PASS (exit 0)** | All guard, extractor, and exit-code `0/2/3/4` cases passed. |
| `tools/check-readonly.sh` | **PASS (exit 0)** | Source check passed; `strace` sub-check skipped (no live DB arg). |
| `tools/check-version-detect.sh` | **PASS (exit 0)** | P1-4 and P1-5 synthetic checks passed. |
| `tools/check-diskio.sh` | **PASS (exit 0)** | P1-12 and overlayfs/PID-change checks passed. |
| `tools/check-proc-monitor.sh` | **PASS (exit 0)** | 12/12 P1-10, P1-11 `F_GETLK` & synthetic `file_lock=no` passed; real `CUBRID` & `unshare` skipped. |
| `tools/check-heap-slots.sh` | **PASS (exit 0)** | P1-2, P1-3, P2-5 synthetic checks passed. |
| `tools/tests/check-repros.sh` (`g++` default) | **FAIL (exit 1)** | Host lacks `/usr/lib64/libubsan.so.1.0.0` for GCC UBSan link. |
| `CXX=clang++ tools/tests/check-repros.sh` | **PASS (exit 0)** | All synthetic ASan+UBSan, Valgrind, and TSan reproducers passed (`repro_p2_3_copy_shadow` skipped without `VINF=`). |
| `diff -u .github/workflows/cub_volmap-release.yml cub_volmap/tools/ci/cub_volmap-release.yml` | **PASS (exit 0)** | Identical (0 diff). |
| `cubrid-static-check` | **Coverage limit** | Tool inspects top-level `src/` only (0 files under `src/`; code resides under `cub_volmap/src/`). |
| Coordinator replays (`repro_f1_f2`, `repro_f3_wrap`, `repro_f4_f5_gen`) | **Confirmed F-1..F-5** | All 5 P2 defects reproduced against pinned `453c4909e727`. |

**Coverage limitations**: No live CUBRID database instance (`demodb`/`lbvdb`) was created/started on this host, so DB-backed scripts (`check-sanitizers.sh`, `check-chain-break.sh`, `check-tracker.sh`, `check-options.sh`, `check-stdout.sh`, `check-storage-format.sh`, `check-vinf-relocated.sh`, `check-running-note.sh`, `check-refresh-fs.sh`, `check-bufmap-flags.sh`) and interactive PTY TUI rendering were not executed dynamically.

**Dropped / Unverified Candidates**:
- `repro_damaged_states.cpp:553` FD leak (`go[0]`/`go[1]`) merged into **F-3** fix note.
- **TUI-1** (`HelpPager` `EINTR`, `pageGrid_.clamp()` lag, `[`/`]` range, `drawInfoBox`, small terminal) and **SS-4** (`walkTracker` `isStopped` prefix) kept as `P3` non-blocking notes without runtime PTY replay.

---

## 6. Budget Accounting

- **Budget Mode**: Bounded (no hard token/cost cap enforced by harness; telemetry unavailable).
- **Agents Used**: 4 parallel read-only `research` subagents (`ondisk-inspector`, `storage-state`, `tui-concurrency-monitor`, `cli-render-build-tests`) + coordinator verification & replay. `Recovery` and `HA` roles marked N/A (external `O_RDONLY` utility).
- **Model Diversity Limitation**: Single-vendor `Gemini Neon (High)` used across all 4 specialist subagents because `invoke_subagent` accepts only Gemini/Orchestrator display names in this harness.
- **Retries**: `check-repros.sh` retried once with `CXX=clang++` due to missing host GCC `libubsan`; coordinator `repro_f1_f2.cpp` iterated twice for synthetic OID/page watermark test setup; 0 subagent retries.
