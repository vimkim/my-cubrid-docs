# Handoff — CUBRID/cubrid#8914 (CBRD-27892) delta re-review

1. **Goal and stop reason.** Re-review of `CUBRID/cubrid#8914` at `f1d8dd7a6ccd` stopped with verdict `changes-required` (`REQUEST_CHANGES`) due to one confirmed blocking P1 crash (`F1`): a cross-partition client `UPDATE` on a `BFILE`/`CFILE` table with an `AFTER UPDATE` trigger crashes `cub_server` (`SIGABRT` at `src/transaction/locator_sr.c:2929`).

2. **Pinned identity.**
   - Repository / PR: `CUBRID/cubrid#8914` (https://github.com/CUBRID/cubrid/pull/8914)
   - Base = Merge base SHA: `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7`
   - Reviewed Head SHA: `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1`
   - Patch SHA-256: `c97ebf060efdb411177bf30c10e6ba4a53653ce7e6d2d5ee61b305f9e10334f8`

3. **Artifacts.**
   - Published docs: `cbrd-27892/code-review-pr8914-f1d8dd7a6c/` (`report.md`, `coverage.md`, `manifest.md`, `handoff.md`, `reviewers/`, `evidence/`).
   - Local run dir: `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8914-f1d8dd7a6c`.

4. **Open items.**
   - **F1 (`P1`, blocking, Level 5 confirmed):** Partition-moving `LC_FLUSH_UPDATE_PRUNE` on a `BFILE`/`CFILE` class decaches `mop` in `locator_mflush()` (`src/transaction/locator_cl.c:4932-4944`) without clearing `mop->lock` (`X_LOCK`) after `ws_update_oid_and_class()` (`:4301`) rebinds `mop` to an unlocked row in the destination partition. Next read fetch crashes `cub_server` (`locator_sr.c:2929`).
   - **CF-2 (`Unverified risk`, source Level 3):** `locator_mflush()` clears `ws_set_lock(mop, NULL_LOCK)` for `LC_IS_FLUSH_INSERT` before `locator_force()` succeeds; if `locator_force()` fails while `OID_ISTEMP(ws_oid(mop))` is still true, `locator_mflush_set_dirty()` does not restore `X_LOCK`. Deferring `ws_set_lock(mop, NULL_LOCK)` into `locator_mflush_force()` after `ws_update_oid_and_class()` succeeds resolves both F1 and CF-2.
   - **Non-blocking P3 notes:** `CF-3` (ABA `!WS_ISDIRTY(object)` hardening), `S1`, `REC-1`, `REC-2` (N2), `REC-3`, `S2`, `N4`–`N7`, `N9`, `N10`.

5. **Remaining scope for next delta review.**
   - Pin the new head pushed after `f1d8dd7a6ccd` and inspect `git diff f1d8dd7a6ccd <new-head>`.
   - Verify the `F1` fix in `src/transaction/locator_cl.c` (and any caller/locking side effects in `locator_mflush` / `locator_mflush_force`), plus whether `CF-2` was also addressed.
   - Confirm no regressions on U1, `LC_FLUSH_UPDATE` same-partition lock retention, and `LC_FLUSH_INSERT` `NULL_LOCK` reset.

6. **Next decisive check (CS_MODE `debug_gcc` build).**
   - Initialize `.cub-workenv`, start `testdb`, and run via `csql -C -u dba testdb`:
     ```sql
     CREATE TABLE pt_cf1 (id INT PRIMARY KEY, b BFILE) PARTITION BY RANGE (id) (
       PARTITION p0 VALUES LESS THAN (10),
       PARTITION p1 VALUES LESS THAN MAXVALUE
     );
     CREATE TABLE log_cf1 (id INT);
     CREATE TRIGGER pt_cf1_au AFTER UPDATE ON pt_cf1 EXECUTE INSERT INTO log_cf1 VALUES (obj.id);
     INSERT INTO pt_cf1 VALUES (1, NULL);
     COMMIT;
     UPDATE pt_cf1 SET id = 20 WHERE id = 1;
     COMMIT;
     SELECT * FROM pt_cf1;
     SELECT * FROM log_cf1;
     ```
   - Expected after fix: `UPDATE` succeeds, `pt_cf1` has `(20, NULL)`, `log_cf1` has `(20)`, and `cub_server` remains healthy. Also test with a non-NULL `BFILE`/`CFILE` value (`CHAR_TO_CFILE('x')`) and check that the relocated file lands in `<root_hfid>_1/ces_*` and survives `DROP PARTITION p0`.

7. **Budget & Finish Conditions.**
   - Next review needs only a focused delta allocation (1 concurrency/workspace reviewer + coordinator CS_MODE replay).
   - Finish when F1 is fixed and verified in CS_MODE without breaking U1 or BFILE column-dir placement, and re-evaluate the formal GitHub review (`APPROVE`).

Resume request: run `cubrid-code-review` for `CUBRID/cubrid#8914` as a delta review from `cbrd-27892/code-review-pr8914-f1d8dd7a6c/manifest.md`, previous head `f1d8dd7a6ccd` -> new head, unresolved ID `F1`.
