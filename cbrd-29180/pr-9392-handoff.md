# Review Handoff — CUBRID/cubrid#9392 (CBRD-29180)

1. **Goal and Reason for Follow-up:**
   - Review of `https://github.com/CUBRID/cubrid/pull/9392` (`[CBRD-29180] Wait for a killed process that still holds a volume lock instead of failing the mount`) finished on the pinned snapshot with verdict `changes-required` (`blocking_count = 3`: `F-01` P1, `F-02` P2, `F-03` P2). Follow-up delta review is required once the author pushes fixes.
2. **Pinned Snapshot & Locations:**
   - **Repository:** `CUBRID/cubrid`
   - **PR:** https://github.com/CUBRID/cubrid/pull/9392
   - **Comparison:** `merge-base..head` (`aa1a13a1f77d7a3a7b5740cd9060ff0ddcade8f2`..`a8c982e8778d2324f749b9cf9f4440ea2761ccec`)
   - **Base / Head SHAs:** `ba3f0138a94cc8d75cc92ae07b0870aaef0ae326` / `a8c982e8778d2324f749b9cf9f4440ea2761ccec`
   - **Patch SHA-256:** `c30265c7366990df6c5e7a86c646aadd464117aa10f7d431a47696614066b94a`
   - **Published docs:** `cbrd-29180/pr-9392-code-review.md`, `cbrd-29180/pr-9392-coverage.md`, `cbrd-29180/pr-9392-handoff.md` in `vimkim/my-cubrid-docs` (`main`)
3. **Confirmed Findings & Open Questions:**
   - `F-01` (`P1`, blocking): `ESRCH` fallthrough in `fileio_lock()` (`src/storage/file_io.c:1107-1197`) allows both multi-waiter simultaneous double-mount and single-waiter lockless mount.
   - `F-02` (`P2`, blocking): TOCTOU `ENOENT` in `fileio_is_exiting_process()` (`src/storage/file_io.c:932-937`) between `kill(pid, 0)` and `fopen("/proc/%d/status", "r")` causes spurious `ER_IO_MOUNT_LOCKED` on a free lock.
   - `F-03` (`P2`, blocking): `fopen(name_info_lock, "w")` truncation + stdio buffering (`src/storage/file_io.c:1170-1185`) causes concurrent waiters to observe 0-byte `__lock` (`user ??? on process 0 of host ???`).
   - `F-04` (`P3`, non-blocking): `fileio_is_exiting_process()` misses `SigPnd` / `tgkill` and lacks `strtoull` overflow validation.
   - `U-01` / `U-02` (unverified risks, source-only): HA `cub_master` `CONFIRM_START` 60 s demotion budget overlap with `FILEIO_MAX_WAIT_EXITING_HOLDER_MSECS = 60000`, and `fileio_lock_la_log_path()` (`applylogdb`) asymmetry.
4. **Inspected & Remaining Scope:**
   - `src/storage/file_io.c` and callers (`boot_sr.c`, `log_page_buffer.c`, `log_writer.c`, `log_applier.c`, `master_heartbeat.c`) were inspected at `a8c982e877`.
   - Remaining upon author push: re-pin new `base..head` SHAs, verify that `fileio_lock()` never exits without succeeding `fileio_lock_file_write()`, verify `ENOENT`/`ESRCH` retry and atomic `lockby` write, re-run the `csql -S` probes against the new head, and check `U-01`/`U-02` decisions.
5. **Resumption:**
   - Invoke `cubrid-code-review` on the new PR #9392 head with reference to `cbrd-29180/pr-9392-code-review.md` and finding IDs `F-01`, `F-02`, `F-03`, `F-04`, `U-01`, `U-02`.
