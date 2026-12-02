# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head 0b5698b5d8 (attempt 4, develop-merge round)

- **Goal:** `cubrid-pr-flow` review, attempt 4, of Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844) at the pinned head `0b5698b5d8`. The round checks that the `develop` merge since the [previous report](../code-review-pr8844-fe04a2e/report.md) (head `fe04a2e1a4`) introduces no regression. It also runs the round-4 ping-pong check.
- **Most consequential result:** the PR's own code introduces no new defect. The merge conflicts were limited to the three error-code files. Moving the new code from -1426 to -1428 is consistent and matches the TC PR. Every replay from the earlier rounds gives identical output. A human reviewer has posted a design-change request ([hornetmj, review comment 4770581375](https://github.com/CUBRID/cubrid/pull/8844#discussion_r4770581375)) that is still open. The request says `ALTER … ADD SUPERCLASS` skips the STORAGE FORCE_INLINE row check that this PR adds for `ADD COLUMN`. The coordinator reproduced the request at this head. The same row-size failure also follows three other clauses: `ALTER … INHERIT`, `ALTER … DROP SUPERCLASS`, and `DROP TABLE` of a superclass. These clauses existed before the PR and the PR does not touch them. Which clauses this PR must cover is a scope decision for the author and the reviewer. **Verdict: `needs-decision`.**

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base (PR base ref) | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Head | `0b5698b5d8879a8e337459a10ea0557e98e01232`, a merge commit (parents `fe04a2e1a4`, `fc874e82ad`) |
| Merge base | `fc874e82ad819596628c9503d260dfd7b7b0756a` |
| Previous reviewed head | `fe04a2e1a40196a048a062b4a98bcfada99a3d64` |
| PR comparison | `git diff fc874e82ad819596628c9503d260dfd7b7b0756a 0b5698b5d8879a8e337459a10ea0557e98e01232`: 9 files, +298/−29, sha256 `78c82b8a96c81fe9cc5d5e921874ecf07f6ead875b71a18c22cff10643ee1317` |
| Incremental comparison (reviewed first) | `git diff fe04a2e1a40196a048a062b4a98bcfada99a3d64 0b5698b5d8879a8e337459a10ea0557e98e01232`: 188 files, +29450/−9601 (a merge of 53 `develop` commits), sha256 `b1389fdec6886725774df54548e1b5f61c5318b965697da786a87ef8e6c94cd2` |
| Snapshot | 2026-12-02 KST. The PR head and base were rechecked before publication. |
| Review mode | `cubrid-code-review`, coordinator only (0 reviewer agents; the reason is under Budget) |

## Verdict and follow-up

- **Verdict:** `needs-decision`. No confirmed defect is attributable to the change (P0 0, P1 0, P2 0, P3 0). An open human design-change request leaves a reproduced row-size gap, so a scope decision is required before merge. See [Decision D-1](#decision-d-1-which-ddl-clauses-run-the-force_inline-row-check).
- **Follow-up review required:** **yes.** First the author and the reviewer settle D-1. Then option A or B needs a delta review of the new check. Option C needs only the updated PR text and a follow-up JIRA, with no code review.
- **Blocking count:** 1. This is the open decision D-1, not a code defect.

## Incremental change (fe04a2e1a4 → 0b5698b5d8)

The head is `Merge remote-tracking branch 'origin/develop' into CBRD-28051`. Its findings:

| Check | Result | Evidence |
|---|---|---|
| The PR's own patch | The patch content is identical to the previous round, except for the error-code lines. Only the hunk offsets moved. | A diff of `git diff 26c69b7c69 fe04a2e1a4` against `git diff fc874e82ad 0b5698b5d8`, with `index`/`@@` lines removed. Level 2. |
| Manual conflict resolution | `git merge-tree --write-tree fe04a2e1a4 fc874e82ad` conflicts only in `msg/en_US.utf8/cubrid.msg`, `msg/ko_KR.utf8/cubrid.msg` and `src/base/error_code.h`. No other file differs from the automatic merge. | Level 2. |
| Error-code renumbering | `develop` took -1426 (`ER_LOG_RESTORE_REFUSED_NO_LOGGING_INDEX`) and -1427 (`ER_HEAP_BESTSPACE_MAP_MISMATCH`). The PR now uses `ER_SM_FIXED_PART_EXCEEDS_MAX_RECORD_SIZE` -1428 and `ER_LAST_ERROR` -1429 ([error_code.h:1833-1839](https://github.com/CUBRID/cubrid/blob/0b5698b5d8879a8e337459a10ea0557e98e01232/src/base/error_code.h#L1833-L1839)). In both catalogs, the `$set 5` IDs run without gaps or duplicates, and 1428 and 1429 (`Last Error`/`마지막 에러`) are in place. No code or engine test hardcodes the number; the tests use the macro. TC PR [cubrid-testcases#4582](https://github.com/CUBRID/cubrid-testcases/pull/4582) already expects `Error:-1428` and no longer contains -1426. | Level 2 plus a catalog-continuity script. At runtime, csql prints catalog message 1428 ("Cannot define class dba.t_err … 16244 bytes … (16236 bytes)"), and the message is looked up by error number. Level 5. |
| The size primitives that the PR mirrors | CBRD-27761 (bestspace map) and CBRD-28268 split `heap_Maxslotted_reclength` and `spage_max_record_size` into `*_for_page_size (db_page_size)` variants. The formula is unchanged. `heap_get_maxslotted_reclength`, `heap_attrinfo_get_record_header_size`, `heap_attrinfo_determine_disk_layout`, `heap_attrinfo_transform_to_disk_internal`, `heap_oos_inline_target_size` and `xlocator_upgrade_instances_domain` have no changed lines. `object_representation*.h` and `object_domain.c` are unchanged. | Level 2. The boundary and threshold replays below give results identical to the previous round. Level 5. |
| Other `develop` hunks in PR-touched files | The `execute_schema.c` changes in `do_create_partition` and `do_add_attribute_from_select_column` come from other tickets and do not overlap the PR's hunks. The `schema_template.c` change in `smt_check_foreign_key` (CBRD-28532) does not reach the size check. | Level 2. |

## Safety facts

| Fact | Evidence |
|---|---|
| The PR behaves as in attempt 3: CREATE/ALTER rejections, the self-reference count, the DROP-time subclass check and the DROP unwind | Run on a fresh `revdb5`: [replay/fc1_fc2](replay/fc1_fc2.out), [drop_unwind](replay/drop_unwind.out) and [drop_unwind2](replay/drop_unwind2.out) (`--no-auto-commit`). With timing lines removed, the output is byte-identical to attempt 3 (matching md5). Level 5. |
| The `ADD COLUMN` FORCE_INLINE check rejects and accepts at the same boundary as a real INSERT, with T=0 and with T=16236 | [replay/threshold_diff.py](replay/threshold_diff.py), [threshold_t0.out](replay/threshold_t0.out) and [threshold_tmax.out](replay/threshold_tmax.out). ALTER rejects k=200 (16280) and k=160 (16240) and accepts k=140, and the next UPDATE succeeds. The twin INSERTs reject k=200 and k=160 and accept k=140 and below. The result matches attempt 3. Level 5. |
| No storage damage | `cubrid checkdb -S revdb5` exits 0 after all replays ([replay/checkdb.out](replay/checkdb.out)). Level 5. |
| The engine tests that the PR changed | `ctest -R "oos_sql_\|oos_workspace"` passes 33/33 ([replay/ctest_oos.out](replay/ctest_oos.out)). Level 5. |

## Decision D-1: which DDL clauses run the FORCE_INLINE row check

**The open request.** On 2026-12-02 hornetmj filed a "설계 변경 요청" (design-change request) at [`execute_schema.c:631`](https://github.com/CUBRID/cubrid/blob/0b5698b5d8879a8e337459a10ea0557e98e01232/src/query/execute_schema.c#L631). The request says `ALTER … ADD SUPERCLASS` adds fixed-length instance columns without rewriting rows, as `ADD COLUMN` does, yet it skips `do_check_force_inline_rows_fit_in_hierarchy`. The request asks the author to apply the same check there.

**Coordinator replay at `0b5698b5d8`.** Each script uses a row with a 16100-byte FORCE_INLINE value and widens the fixed part by 200 bytes:

| DDL | DDL result | Next `UPDATE … SET v = v + 1` of the row | Evidence |
|---|---|---|---|
| `ALTER TABLE f1_add ADD COLUMN pad BIT(1600)` | Rejected with -1397 (16356 > 16236); no column added | Not applicable | [replay/addsuper.out](replay/addsuper.out) |
| `ALTER TABLE f1_sub ADD SUPERCLASS f1_sup` (`f1_sup (pad BIT(1600))`) | **Accepted**; `pad` added | **Fails** with -1397 (16356 > 16236); `v` stays 0 | [replay/addsuper.out](replay/addsuper.out) |
| `ALTER TABLE i_c INHERIT x OF i_b` (`x` changes from `BIT(8)` to `BIT(1600)`) | **Accepted** | **Fails** with -1397 | [replay/inherit_resolution.out](replay/inherit_resolution.out) |
| `ALTER TABLE d_c DROP SUPERCLASS d_a` (`x` resolves to `d_b`'s `BIT(1600)`) | **Accepted** | **Fails** with -1397 | [replay/inherit_resolution.out](replay/inherit_resolution.out) |
| `DROP TABLE r_a` (subclass `r_c`'s `x` resolves to `r_b`'s `BIT(1600)`) | **Accepted**. `check_min_record_size_of_subclasses` passes because the fixed part alone fits. | **Fails** with -1397. The same UPDATE succeeded before the DROP. | [replay/dropsuper_resolution.out](replay/dropsuper_resolution.out) |

**Attribution.** The PR calls the row check only in the `PT_ADD_ATTR_MTHD` branch ([execute_schema.c:631-645](https://github.com/CUBRID/cubrid/blob/0b5698b5d8879a8e337459a10ea0557e98e01232/src/query/execute_schema.c#L631-L645)). It does not change `PT_ADD_SUPCLASS` (L939), `PT_DROP_SUPCLASS` (L976) or `PT_RENAME_RESOLUTION` (L1193). In `sm_delete_class_mop` it adds only the fixed-part check ([schema_manager.c:13979](https://github.com/CUBRID/cubrid/blob/0b5698b5d8879a8e337459a10ea0557e98e01232/src/object/schema_manager.c#L13979)). On `develop`, all four clauses, and `ADD COLUMN` too, accept the DDL. So these four results are not regressions; they are a **pre-existing gap with the root cause that this PR fixes for `ADD COLUMN`**: a DDL grows the fixed part of an existing class without rewriting its rows. The PR's Purpose and Remarks name only `ADD COLUMN`. The "검사 범위 밖" (out of scope) note covers only classes without FORCE_INLINE.

**Why this is a decision, not a plain bug.** The PR does what its description claims, and the gap existed before it. Closing the gap changes the scope of DDL rejection and the cost of DDL:
- The check-only scan lays out rows with the installed new representation. It therefore has to run after `dbt_finish_class`, with a savepoint to roll back to. `ADD SUPERCLASS`, `DROP SUPERCLASS` and `INHERIT` end at the shared `dbt_finish_class` at the end of `do_alter_one_clause_with_template`, which takes no savepoint. The `DROP TABLE` path runs in `sm_delete_class_mop` in the schema manager, which cannot reach the `execute_schema.c` helper. Covering it needs a new hook there or a check moved into the schema manager.
- `DROP TABLE` of a superclass would then scan the rows of subclasses that have FORCE_INLINE columns. Scanning only when the minimum record size grows bounds the cost, but this is a behavior and latency change that the PR description does not yet state.

**Options.**
- **A. Cover every clause in this PR (recommended).** Run the FORCE_INLINE row check after every DDL that can widen the resolved instance attributes of an existing class without rewriting its rows: `ADD SUPERCLASS`, `INHERIT`, `DROP SUPERCLASS`, and `DROP TABLE` of a superclass. Run it only when `sm_min_record_size` grows, under a savepoint, ideally from one shared helper. Add the five scenarios above to `cbrd_28051_force_inline_add_column.sql`. This removes the clause-dependent behavior that the reviewer objects to. It costs a larger delta and another review round.
- **B. Cover only `ADD SUPERCLASS` in this PR**, as the review comment literally asks. Document `INHERIT`, `DROP SUPERCLASS` and `DROP TABLE` of a superclass in Remarks "검사 범위 밖", and file a follow-up JIRA. The delta is smaller, but the same inconsistency remains on three clauses.
- **C. Keep the current scope.** Reply to the reviewer that all four clauses are pre-existing and out of scope. List them in Remarks, and file one follow-up JIRA that covers them. No code changes; whether this is acceptable is up to the reviewer.

## Ping-pong check (round 4)

| Round | Head | Result | Resolution |
|---|---|---|---|
| 1 | `42671ec188` | F-C1 to F-C4 (P3) | Fixed in `37dd43c4cc` |
| 2 | `37dd43c4cc` | F-D1 (P3, template leak on a rejected DROP) | Fixed in `fe04a2e1a4` |
| 3 | `7bcd434255` / `fe04a2e1a4` | develop merge clean; F-D1 verified fixed | No confirmed findings |
| 4 | `0b5698b5d8` | develop merge clean; no PR-attributable finding | D-1 (human design request) open |

The automated rounds did not oscillate. Each finding was fixed once and stayed fixed, and no round reversed an earlier style choice. The only remaining disagreement is D-1. It comes from a human reviewer and concerns scope (which DDL clauses this PR guards), not an implementation error in the submitted code. That is why this round returns `needs-decision` instead of `changes-required`.

## Coverage and verification

See [coverage.md](coverage.md). The checks below ran at `0b5698b5d8` (`debug_gcc`, 16K page, `csql -S` on a fresh `revdb5`):

| Check | Command | Result |
|---|---|---|
| Build | `just build-and-install-wait`, then `ninja -k 0` with `JAVA_HOME=/usr/lib/jvm/java-17-openjdk`, then `cmake --install build_preset_debug_gcc` | Engine, csql and all PR-touched targets built with no warning in `schema_manager.c` or `execute_schema.c`, and the install succeeded. Two unit-test objects fail to compile; see "Pre-existing, not attributable" below. The first attempt also failed in the Gradle PL build under the system JDK 27 (an environment problem); the rebuild with JDK 17 fixed it. |
| Regression replays | `csql -S -u dba revdb5 -i replay/{errcode,fc1_fc2,drop_unwind}.sql`, plus `--no-auto-commit … drop_unwind2.sql` | Identical to attempt 3 |
| Threshold differential | `python3 -I replay/threshold_diff.py {t0,tm}`; csql with the default config, and with `CUBRID_CONF_FILE=replay/cubrid_tmax.conf` (`oos_trigger_threshold=16236`) | Identical to attempt 3 |
| D-1 replays | `replay/addsuper.sql`, `replay/inherit_resolution.sql`, `replay/dropsuper_resolution.sql` | Reproduced, as in the table above |
| ctest | `ctest -R "oos_sql_\|oos_workspace" --output-on-failure` | 33/33 passed |
| checkdb | `cubrid checkdb -S revdb5` | Exit 0 |

**Not run:** the full ctest suite (two OOS vacuum test binaries do not build on `develop`), client/server mode, the testcase SQL suite, HA, and page sizes other than 16K. The PR's CI at this head had not started when the snapshot was taken (`cubrid-ci status 8844`: NOT OBSERVED).

**Pre-existing, not attributable to this PR:**
- `unit_tests/oos/test_oos_vacuum_server.cpp:1243` and `test_oos_real_vacuum_server.cpp:1048,1096` call `heap_alloc_new_pages` with 5 arguments. CBRD-27761 added a sixth parameter, `cubstorage::bestspace *`. `develop` tip `fc874e82ad` has the same source and the same break, so it is an interaction between two `develop` commits. The PR does not touch these files.
- The remaining `goto end` exits in `sm_delete_class_mop` that leak `template_` are unchanged from the previous report.

## Non-blocking notes (carried over)

1. A DROP rejected by the subclass check reports -1428 as "Cannot define class <subclass> …". The wording may confuse a user who issued only a DROP. The PR Remarks already state this.

## Budget accounting

- **Mode:** bounded (the default). No hard cap was enforced.
- **Agents:** none; the coordinator worked alone. The PR's own patch is unchanged apart from the renumbering. The merge conflicted in only three error-code files. The develop interaction with the size primitives could be checked by reading source and by re-running the earlier replays. Reviewer agents would not have reduced the remaining uncertainty, which is a scope decision.
- **Work:** one failed build, two keep-going rebuilds, one install, seven replay scripts (two threshold configurations), one ctest subset and one `checkdb`.
- **Usage:** no usage telemetry was available.

## Artifacts

- **Published with this report:** [coverage.md](coverage.md), [manifest.md](manifest.md), [handoff.md](handoff.md) and [replay/](replay/). The 724 KB threshold SQL files are not published; `threshold_diff.py` regenerates them.
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-0b5698b5d8-a4/`.
