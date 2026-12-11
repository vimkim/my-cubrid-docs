# Coverage — CUBRID/cubrid#8982 (head 5897202a99cb) + CUBRID/cubrid-testcases-private-ex#5492 (head b3035a704046)

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/transaction/log_manager.c` `log_repl_data_dump`: parses every LOG_REPLICATION_DATA payload layout (row, UPDATE_START/END, OOS markers, `_db_serial` issue/write-back) | engine reviewer (opus) | Level 3 source path (single writer `repl_log_insert_internal`); level 5 for INSERT/UPDATE/DELETE/serial via coordinator TC run at head | cleared | none |
| Same function: zero-length `LOG_REPLICATION_STATEMENT` record with RVREPL_DATA_* rcvindex | engine reviewer | Level 3 (locator_sr.c:10664 writes length 0; new code rejects `length <= 0`) | cleared — improvement over base, which read past the record | none |
| Shared challenge: data-relative MAX_ALIGNMENT padding in `repl_key_unpack_log` vs absolute `or_get_align64` in `or_unpack_mem_value` | engine reviewer (opus) + coordinator (independently) | Level 3 both seats (aligned page buffer, 16-byte LOG_HDRPAGE, DOUBLE_ALIGNMENT offsets, malloc spanning path, no zip, TDE decrypt in place); level 5: `dba.tbl_with_a_longer_name` (key needs 4-byte pad) prints K[22] at head | cleared | none |
| Systems: link of `replication_key.c` into SA/server, header, casts, failure path cleanup, ignored `or_unpack_mem_value` return | engine reviewer | Level 2–4: CMake lists; head debug build exit 0 (evidence/build-head.log); cubrid-static-check 0 new (evidence/static-check-2.md) | cleared | none |
| HA: server write path, log shipping, applylogdb unchanged; no format change | engine reviewer | Level 2: `log_repl_data_dump` is static, reached only via `xlog_dump` ← diagdb (util_sa.c:1971) | not affected | none |
| Pre-#7374 (no RK digest) record acceptance by `repl_key_unpack_log` | engine reviewer → coordinator probe | Level 4 for the parser (probe-sh1); level 3 that the old writer left an untrimmed tail (`git show fcf619e9b6^`) | pre-existing P3 note (SH-1), not introduced | optional: soften PR description wording |
| Concurrency | coordinator | N/A: diagdb runs SA on a stopped DB; the change touches only a stateless static formatter | not applicable | none |
| Recovery / storage | coordinator | N/A: read-only dump of log records; no log production, page write, or recovery handler changed | not applicable | none |
| Performance | coordinator | N/A: diagnostic utility path, O(record length) parse | not applicable | none |
| `shell/_06_issues/_26_2h/cbrd_28496/cases/cbrd_28496.sh` rulebook conformance | TC reviewer (sonnet) | shell/rules/writing-rules.md, test-perspectives.md, shell/AGENTS.md; cubrid-tc-rules-check exit 0 (shell suite not implemented → manual) | conforms; P3 F-6/F-7 metadata | optional |
| TC logic: diagdb prompt answers, record-line capture, expected class/key strings | TC reviewer + coordinator run | Level 3 source + level 5 coordinator contained testkit run at head: 7/7 OK, verify success=1 fail=0 | cleared | none |
| TC fails without the fix | TC reviewer | Level 3 source argument + author's base run (NOK 7/7 debug/release) | not replayed by coordinator | optional |
| TC robustness / diagnostics | TC reviewer | F-1..F-5 (P3) | non-blocking | optional hardening |

Shared challenge question: "Is the key pointer from `repl_key_unpack_log` correctly aligned for `or_unpack_mem_value` on every dump path?" Seats: engine reviewer (opus) and coordinator (opus, parent). Both independently concluded yes; coordinator execution evidence (long class name, 4-byte pre-key pad) agrees. Model diversity: the second seat used the same model family as the first; the sonnet seat was assigned to the TC.
