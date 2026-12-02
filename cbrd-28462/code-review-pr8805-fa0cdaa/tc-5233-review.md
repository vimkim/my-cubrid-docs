# TC review — CUBRID/cubrid-testcases-private-ex#5233 (head c10bfdfd40564f6cc76b90f0a12c142546e51833)
Companion to CUBRID/cubrid#8805. This is a light review.

- **Is it a placeholder?** No. It adds one file, `shell/_40_guava/cbrd_28462/cases/cbrd_28462.sh` (+77), and it is a real regression TC.
- **Does it exercise the changed behavior?** Yes. It sets 4K pages, `double_write_buffer_size=33554432` and `double_write_buffer_blocks=1`, which gives one block of 8192 pages: the only configuration where the old float log2 is wrong. `createdb` alone writes past slot 4096, so a base debug build fails at step 1 with the `dwb_acquire_next_slot` assert. The author reports base debug 4 NOK and head debug 4 OK. Step 3 runs a server-mode workload (120k INSERT, 60k UPDATE, `data_buffer_size=16M`), so the server-side DWB flush path is covered too.
- **Are the expected answers right?** Yes: createdb rc 0; size shown in paramdump, and blocks=1 checked in cubrid.conf (the parameter is hidden, which the TC explains); the count of rows with b='y' is 60000 (rows with even `a` out of 1..120000); checkdb rc 0.
- **Does it fit shell TC conventions?** Yes. It uses `init test`, `change_db_parameter` with `finish` (`restore_all_conf` restores cubrid.conf), `write_ok`/`write_nok`, and its own DB directory, which it cleans up and deletes. The `:<< END` description block before the shebang appears in many existing TCs (182 files).
- **Optional nits (not blocking):**
  1. Line 58: `grep -c "60000" csql.log` matches any line that contains 60000, not only the `count(*)` result. If csql echoes the UPDATE row count (unconfirmed), the check would pass even when the SELECT failed. Matching the result line more strictly, or checking for no `ERROR`, would make the check exact.
  2. Line 52: the INSERT relies on `db_class` having at least 50 rows (50^3 ≥ 120000). That holds today (the author's run passed), but it depends on the size of the catalog.
  3. Information only: the CI shell job runs a release build. On base, a release build has no assert, so an out-of-bounds access may not fail deterministically. This TC is a firm regression guard mainly in debug builds. That is fine to accept, but worth knowing.
- **Verdict:** acceptable as is. The nits are optional.
- **Merge handling:** the TC PR stays open until the final `/cubrid-pr-merge` handoff. Do not merge or close it from this review.
