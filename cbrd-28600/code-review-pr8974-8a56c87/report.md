# Code review: CUBRID/cubrid#8974 and CUBRID/cubrid-testcases-private-ex#5481 (CBRD-28600)

Goal: a full first review of the engine fix and its shell TC. The fix stops `cubrid compactdb -S` from aborting on debug and optdebug builds after a table used as a column domain is dropped.

**Result: neither PR has a confirmed defect.**

- **Engine.** The PR deletes a debug-only assert in `catcls_get_or_value_from_buffer`. That assert rejected catalog instance rows with 1-byte variable offsets. compactdb pass 1 writes such rows, and the reader body already decodes them correctly.
- **Runtime evidence.** On a local debug build of the head:
  - a gdb probe shows a 1-byte `_db_domain` row reaching the former assert site during `compactdb -S`;
  - the new TC passes 6/6.
- **Findings.** Every finding is P3 or a nit, and none blocks merge.

## Snapshot

| | Engine | TC |
|---|---|---|
| PR | [CUBRID/cubrid#8974](https://github.com/CUBRID/cubrid/pull/8974) (author hornetmj) | [CUBRID/cubrid-testcases-private-ex#5481](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5481) (tc-sync bot, branch `tc/pr-8974`) |
| Base = merge-base | `8af5558c64ae102e2148f75e33bfb8a44797ff01` (develop) | `57e5665dbe5ce3f5588c89c25493c22f243e3173` (develop) |
| Head | `8a56c8717501a89358cbd1e5dbd9b7a58d2a1818` | `d162bbda8693928579637fd11d72a232320d613f` |
| Changed paths | `src/storage/catalog_class.c` (+4/−2) | `shell/_06_issues/_26_2h/cbrd_28600/cases/cbrd_28600.sh` (new, +102) |
| Comparison | `git diff 8af5558c… 8a56c871…` (patch sha256 `d89610c7…`) | `git diff 57e5665d… d162bbda…` (patch sha256 `becc6322…`) |

The base and head SHAs of both PRs were rechecked before publication and had not moved.

## Verdict and follow-up

| PR | Verdict | Blocking | Follow-up review required |
|---|---|---|---|
| #8974 engine | `no-confirmed-findings` | 0 | **No.** Every applicable invariant is covered, and no material risk is left unverified. |
| #5481 TC | `no-confirmed-findings` | 0 | **No.** The P3 items below are optional hardening and rulebook items. Before merge, the bot's default title must still be replaced (TC-8). |

## What changed

On base, `catcls_get_or_value_from_buffer` ([catalog_class.c](https://github.com/CUBRID/cubrid/blob/8a56c8717501a89358cbd1e5dbd9b7a58d2a1818/src/storage/catalog_class.c#L3343-L3420)) asserted `offset_size == 4 || offset_size == 2` at line 3371. Two writers produce catalog instance rows:

- **The catalog writer.** `catcls_put_or_value_into_buffer` always writes 4-byte offsets.
- **compactdb pass 1.**
  - It walks every class except the root class (`compactdb.c:247-252`), so `_db_*` rows are included.
  - It nulls references to deleted objects, then rewrites the row through `desc_obj_to_disk` and `object_disk_size` (`load_object.c:222-285`).
  - `object_disk_size` picks 1-byte offsets when the row is no larger than 127 bytes.
  - `process_class` then marks the class dirty (`sm_destroy_representations`).
  - At commit, `catcls_update_catalog_classes` → `catcls_update_instance` → `catcls_get_or_value_from_record` reads those rows again. A 1-byte row then hits the assert, and the process exits with rc 254.

The body of the reader already reads the variable table with the record's own size (`or_get_var_table_internal (…, offset_size)`, CBRD-24505 / `1787a1139`). The PR therefore removes only the assert and adds a comment.

- The intermediate commit `f10c2192e` widened the assert to 1/2/4. `8a56c8717` then deleted it, because `OR_GET_OFFSET_SIZE` can only return 1, 2 or 4.
- Release builds already compiled this assert out (`NDEBUG`).

## Safety facts and effects outside the diff

1. **The reader decodes 1-, 2- and 4-byte rows identically.** Evidence: level 4 for the helper, level 5 end to end.
   - `or_get_var_table_internal` advances by `DB_ALIGN (offset_size*(n+1), 4)`, which matches `OR_VAR_TABLE_SIZE_INTERNAL` in the generic writer.
   - Nothing later in the function depends on offset size. The fixed area uses `repr_p->fixed_length`, and variables are read in sequence by self-describing readvals.
   - **Probes on production code.** Both reviewers linked probes against the production object file or `libcubridsa.so`. These returned identical (offset, length) tables for all three sizes.
   - **Head runtime, compactdb (coordinator).**
     - `compactdb -S` decoded one 1-byte row in the probe ([gdb probe](evidence/gdb-probe-1byte-bt.txt): 1 × `offset_size=1`, 804 × `offset_size=4`). The backtrace is `catcls_update_instance` → `catcls_get_or_value_from_record` → `catcls_get_or_value_from_buffer`.
     - The process exited normally.
   - **Head runtime, follow-up DDL (coordinator).**
     - A second compactdb followed by `ALTER TABLE b RENAME COLUMN` and `ADD COLUMN` decoded the same 1-byte row twice more.
     - The catalog then showed the 4 expected columns, and checkdb returned 0 ([DDL probe](evidence/ddl-after-compact-probe.txt)).
2. **The removed assert detected no corruption.** Level 4.
   - An exhaustive probe over all 2^32 header words returned `size1=2^30 size2=2^30 size4=2^31 other=0` (engine-boundary report).
   - A corrupt flag value of 0 or 3 decodes as 4 and never reached the assert.
   - The base assert failed exactly for valid 1-byte rows.
3. **Release behavior is unchanged.** Level 4.
   - Two reviewers preprocessed base and head `catalog_class.c` independently, under both `-DNDEBUG` and debug.
   - The only difference is the removed `(static_cast<void> (0));` plus `__LINE__` shifts of +2 in later `er_set` calls (log text only).
4. **No other 4-byte-only reader can receive a catalog instance row.** Level 3. This was the shared question, answered independently by opus and sonnet. Both enumerated the same sites and reached the same verdict.
   - **The remaining 4-byte-only reads all parse class records:**
     - `catcls_get_or_value_from_class_record` (catalog_class.c:3571);
     - the `or_get_var_table` sub-object readers in catalog_class.c;
     - the `or_class_*` / `or_get_*representation` asserts in object_representation_sr.c;
     - `OR_FIXED_ATTRIBUTES_OFFSET` in locator_sr.c;
     - `tf_disk_to_class`.
   - Class records are written only by `tf_class_to_disk`, with 4-byte offsets. compactdb skips instances of the root class, so it never rewrites a class record.
   - Every other reader of instance rows goes through `OR_GET_OFFSET_SIZE`: `heap_attrinfo_*`, `locator_update_index`, `catcls_get_db_collation` and similar, the HA applier `la_disk_to_obj`, and `desc_disk_to_obj`.
5. **Recovery and HA are unaffected.** Level 2–3.
   - Heap undo and redo (`heap_rv_undoredo_update`) copy the record as opaque bytes and do not decode it.
   - No restart path decodes catalog instance rows with a 4-byte assumption.
   - Catalog row changes are never replication items: `need_replication=false` / `repl_info=NULL` at catalog_class.c:3945/4038/4256.
   - compactdb `-S` runs offline in SA mode.
6. **Concurrency is unaffected.** The change removes a side-effect-free assert, and no lock, latch or visibility code changes. Not applicable.

## Confirmed findings

None.

## Non-blocking notes (P3 and nits)

### Engine #8974

- **E-1 (nit, comment wording).**
  - The new comment names only "compactdb pass 1 nulls a reference to a deleted object".
  - Pass 1 also rewrites rows whose representation is old (`updated_flag`, compactdb.c:532). Those rows go through the same writer and can also carry 1- or 2-byte offsets.
  - Optional fix: wording only.
- **E-2 (nit, PR description).**
  - The description implies that such rows are rewritten as 4-byte at the next catalog update.
  - In fact `catcls_update_instance` rewrites a row only when one of its values changed (`uflag`, catalog_class.c:4221/4228). Unchanged rows keep their 1- or 2-byte offsets, which is harmless now.
- **E-3 (informational, unverified).** Online compactdb (CS mode, `-C -d`) can probably produce the same row shape.
  - In `compactdb_sr.c`, `locator_attribute_info_force` → `heap_attrinfo_*` picks 1-byte offsets for small rows.
  - The reader-side fix covers that mode as well. Whether base aborts in CS mode was not run.
- **E-4 (nit).** `SHORT_VAR_OFFSET_SIZE` (object_representation.h:606) is now unused. It could be removed in a later cleanup.

### TC #5481

All items are from the [TC reviewer report](reviewers/tc.md). The coordinator checked the rule texts in `shell/rules/test-perspectives.md` and `shell/AGENTS.md`.

- **TC-1 (P3): no verdict proves the TC reached the bug path** (test-perspectives.md:17).
  - Both compactdb verdicts check only the exit code.
  - Jira notes that the `v1 bit varying` column is needed for the repro, and the reason is not explained. If a later engine change stopped this setup from producing a 1-byte row, the TC would keep passing without covering the bug.
  - Coordinator check on the head: `compactdb -S -v` on the same setup prints `Class _db_domain` / `Updating object.` once ([tc1 probe](evidence/tc1-verbose-probe.txt)). So the TC reaches the path today, and a verdict on that line is a cheap guard.
- **TC-2 (P3): the Jira post-fix checks list a third compactdb, which the TC omits** (test-perspectives.md:7).
  - The Jira list runs a third compactdb after the ALTER. The TC runs two compactdb calls, and the PR does not say why the third is left out.
  - Fix: add one line, or note the reason in the PR.
- **TC-3 (P3, unverified): no client-server scenario** (test-perspectives.md:11). See E-3. The cheapest decisive check is `compactdb -C -v -d` with the server running, on a base debug build.
- **TC-7 (P3): weak NOK message.** If compactdb fails without an assert line, for example with `Only N out of M objects processed` (rc 1), the NOK message is empty, and cleanup then deletes the log. The neighboring TCs pass the log text instead.
- **TC-8 (P3, merge-time):** the PR title is still the bot default, `[CBRD-28600] Draft: TC changes for PR CUBRID/cubrid#8974`. shell/AGENTS.md:36 requires replacing it before merge. The PR body also lacks the base/head results, which are only in the engine PR.
- **TC-4, TC-5, TC-6 (nits):**
  - the DESCRIPTION does not say that the BIT VARYING column and `dont_reuse_oid` are needed for the repro;
  - `v1` is never read back after compaction;
  - the grep patterns are not anchored, and `[ ${cnt:-0} -eq 1 ]` is unquoted (no false match found).

## Checks run

| Check | Revision / configuration | Result | Artifact |
|---|---|---|---|
| Build and install `debug_gcc` (`just configure-build-and-install`) | engine 8a56c8717501 | exit 0 | run-dir `evidence/build-head-debug.log` |
| `cubrid-static-check 8af5558c… 8a56c871…` | head | cppcheck 0, clang-tidy bugprone 0, CPD 0, lizard 0 (CCN 21→20) | [static-check](evidence/static-check.md) |
| Focused native shell run (testkit, contained, `scenario_disk=on`) of `shell/_06_issues/_26_2h/cbrd_28600` | engine 8a56c8717501 debug; TC d162bbda8693; CTP 3c2e991 | 6/6 assertions OK (compactdb 1, compactdb 2, checkdb, select, alter, drop). `testkit-focused.py verify`: total=1 success=1 fail=0. Runner exit 0 | [tc-head-verify](evidence/head-debug-tc-verify.txt) |
| gdb probe at catalog_class.c:3375 during `cub_admin compactdb -S` (TC setup) | head debug | 1 × `offset_size=1` via `catcls_update_instance`, exit normal | [cmd](evidence/gdb-probe.cmd), [summary](evidence/gdb-probe-summary.txt), [bt](evidence/gdb-probe-1byte-bt.txt) |
| Second compactdb, then RENAME and ADD COLUMN under gdb, then checkdb | head debug | compactdb rc 0; two 1-byte decodes; DDL OK; checkdb 0 | [DDL probe](evidence/ddl-after-compact-probe.txt) |
| `compactdb -S -v` on the TC setup | head debug | rc 0; `_db_domain` 1 object updated, `dba.b` 1 | [tc1 probe](evidence/tc1-verbose-probe.txt) |
| Reviewer probes: `OR_GET_OFFSET_SIZE` exhaustive; `or_get_var_table_internal` 1/2/4; preprocessed base/head diff | production objects from head | as stated in safety facts 1–3 | [engine-core](reviewers/engine-core.md), [engine-boundary](reviewers/engine-boundary.md) |
| `cubrid-tc-rules-check --branch d162bbda… --base 57e5665d…` | TC head | PASS, 0 TC files checked (shell suite not implemented, so the rulebook was applied manually). `--base origin/develop` exited 2 because this worktree's `origin` is the engine repo | [TC reviewer](reviewers/tc.md) |
| Existing CI (TC reviewer, `cubrid-tcc`) | gha-ci at 8a56c8717501, optdebug shell | `cbrd_28600.sh` passed in two snapshots | [TC reviewer](reviewers/tc.md) |

**Not run:**

- **The TC against a base build.** The fail-before evidence is the combination of these:
  - the author's base debug/optdebug NOK (rc 254 at catalog_class.c:3371);
  - the reporter's backtrace in Jira (`offset_size = 1`);
  - the preprocessed base, which shows that exact `__assert_fail` at line 3371;
  - the head gdb probe above, which shows that this setup delivers `offset_size=1` to that line.
- **CS-mode compactdb** (E-3 / TC-3).
- **A release build.** Its code is semantically identical to base.

None of these changes the verdict.

## Coverage

See [coverage.md](coverage.md). Every changed path has an owner.

- The shared question was answered independently by engine-core (opus) and engine-boundary (sonnet): whether any other reader can receive a 1- or 2-byte catalog instance row and assume 4-byte offsets. Both answered no.
- Concurrency and HA are not applicable, for the code-based reasons given above.
- Reviewer reports:
  - [engine-core](reviewers/engine-core.md) (Systems, Storage, Recovery)
  - [engine-boundary](reviewers/engine-boundary.md) (Concurrency, HA, consumers)
  - [tc](reviewers/tc.md)

**Rejected hypotheses:**

- engine-core rejected three: the removed assert as a corruption detector, a change to release behavior, and class-record readers receiving rows rewritten by compactdb;
- engine-boundary rejected five, including HA applier decode and `upgradedb` writing small-offset catalog rows.

**Pre-existing items, not attributed to this PR:**

- `put_varinfo` does not align each variable length the way `tf_mem_to_disk` does;
- `vars == NULL` is treated as out-of-memory when `n_variable == 0`, which cannot occur for catalog classes.

## Budget

- **Mode:** bounded. No absolute budget was given, and no hard cap was enforced.
- **Agents:** 3 subagents, no retries.

  | Reviewer | Model, effort | Tokens (approx.) | Time |
  |---|---|---|---|
  | engine-core | opus, xhigh | 222k | 10.1 min |
  | engine-boundary | sonnet, xhigh | 255k | 12.2 min |
  | tc | sonnet, xhigh | 269k | 14.2 min |

- **Targets:** all three were met (40, 40 and 35 min).
- **Coordinator usage:** not measured. It covered the head debug build, the static check, one contained TC run, three gdb/CLI probes, adjudication and publication.
