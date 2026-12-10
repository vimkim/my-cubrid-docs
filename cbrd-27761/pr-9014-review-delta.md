# Code review (delta): CUBRID/cubrid#9014 at head `37718b5968`

- PR: [CUBRID/cubrid#9014](https://github.com/CUBRID/cubrid/pull/9014) by YeunjunLee, `develop` ← `CBRD-27761-estimates`, ticket [CBRD-27761](http://jira.cubrid.org/browse/CBRD-27761).
- Reviewed snapshot:
  - Head: `37718b596812a1fc684ffc1f5f5bcfc9377b751c`.
  - Merge base: `7c76e826b616c900b7ac2534dd9ded6f774c0ad1`.
  - The develop tip at review time is `d4aef363ca9d83a841cbebee210405b77a050a8e`. The review uses the merge base, as requested.
- Comparisons:
  - Full PR: `git diff 7c76e826b616c900b7ac2534dd9ded6f774c0ad1 37718b596812a1fc684ffc1f5f5bcfc9377b751c`. 6 files, +119/−10. Patch sha256 `a798ddc3d02a6b5d649be9fb93edbc305c86600b1f2b557e489d6f89b6629f26`.
  - Delta since the previous review: `git diff 91bc5da78fae25740bacde94646979ba0649299d 37718b596812a1fc684ffc1f5f5bcfc9377b751c`. 3 files, +22/−4. Patch sha256 `9051afc0253ef0f76ce0691cc5992c1b82fab58d82fde7988b9496d28ebd3d75`.
- Previous review: [pr-9014-review.md](pr-9014-review.md), at head `91bc5da78f`. It found no confirmed defect and raised non-blocking R1 and R2. This report keeps their IDs.
- Review date: 2026-12-11 (KST).
- Reviewer: vimkim's review workflow (`cubrid-code-review`). It ran a coordinator and 2 specialist agents, and the coordinator replayed the findings at runtime.
- Paired TC PRs:
  - [cubrid-testcases#4800](https://github.com/CUBRID/cubrid-testcases/pull/4800): bot draft, 0 changed files.
  - [cubrid-testcases-private-ex#5536](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/5536): draft, case 4 added to `cbrd_27761`. Its review was not requested here.

## Goal and result

The goal was a delta re-review of commit `37718b5968`, which answers R1 and R2 of the previous review:

- `heap_get_num_objects ()` now records the values it writes as the written baseline.
- compactdb (`xheap_reclaim_addresses ()`) now forgets the baseline.
- `heap_bestspace_checkpoint ()` now pins the bestspaces even after step a fails, so step c still runs.

**Verdict: no confirmed P0, P1 or P2 defect. There is one confirmed P3 (C1, non-blocking). Blocking count: 0. Follow-up review required: no.**

| Item | Result |
|---|---|
| R1 for the exact count | Fixed. Replayed at runtime. |
| R1 for compactdb | Fixed when compactdb commits, or rolls back with no checkpoint in between. Replayed at runtime. |
| R2 | Fixed: step c now runs after step a fails. |
| C1 | A gap remains: if a checkpoint runs between compactdb's header update and its rollback, step c skips the write that the header needs. Both reviewers found it independently, and the coordinator reproduced it on a running server. |

C1 affects only the approximate record count after a restart, and it heals itself. So it is a P3 that does not block merge.

## Confirmed findings

### C1 (P3, non-blocking): if compactdb rolls back after a checkpoint in its window, the restart loads the header from before the compaction

- **Location.**
  - The forget, before the logged change: [heap_file.c:6667–6670](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/heap_file.c#L6667-L6670).
  - Step c's check and baseline set: [heap_file.c:22454](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/heap_file.c#L22454), [22469–22478](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/heap_file.c#L22469-L22478).
  - The undo, which is a plain `memcpy` of the 76 logged header bytes (these include `num_recs` and `recs_sumlen`) and leaves the bestspace alone: [`heap_rv_undoredo_stats ()` heap_file.c:20185](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/heap_file.c#L20185).
- **Invariant.**
  - The PR guarantees that a clean restart loads the estimates the server held at shutdown.
  - The new comment says "so the next checkpoint writes the estimates, whatever the header then has".
  - Both hold only if no step c runs between the reclaim and the end of the compactdb transaction.
- **Sequence.**
  1. T1 (compactdb, X lock on the class) runs `xheap_reclaim_addresses ()` under the header write latch. It calls `set_estimates (E1)`, then `forget_written_estimates ()`, then logs `RVHF_STATS` (undo H0, redo E1), then updates the header to E1. Then it releases the latch. T1 is still open: the client commits only after the server replies ([compactdb_cl.c:1233–1244](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/executables/compactdb_cl.c#L1233-L1244)).
  2. A checkpoint's step c sees E1 ≠ MAX and writes E1, which the header already holds. It sets the baseline to E1.
  3. T1 aborts. The paths are: the commit fails (`error_exit`), the client dies or disconnects, `killtran`, or a server stop. A server stop runs `log_abort_all_active_transaction ()` ([boot_sr.c:3165](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/transaction/boot_sr.c#L3165)) before its own step c ([boot_sr.c:3192](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/transaction/boot_sr.c#L3192)). The undo puts the header back to H0. The estimates and the baseline both stay E1.
  4. No DML on the class follows. Every later step c, and the shutdown pass, sees estimates == baseline and skips. The disk header keeps H0.
  5. After a restart the bestspace loads H0, not the E1 that memory had.
- **Reproduction** (coordinator, Level 5, on head `37718b5968`, preset `debug_gcc`, a disposable database):
  - Script: [`replay-c1.sh`](#appendix-c1-replay-script) (appendix).
  - Setup: tables `ta` and `tb` get 10 committed rows and 5 rolled-back rows, then a restart, then 1 insert so that the bestspace is resident. Each table then has estimate 16, `count(*)` 11 and header 15.
  - For each table, `cubrid compactdb -C rv9014c dba.<t>` runs under gdb with `break heap_reclaim_addresses`, then `finish`. For `ta` only, `;checkpoint` then runs from `csql --sysadm`. Then gdb `kill`s the client, so the server aborts T1. Last comes a clean `cubrid server stop` and `start`.
  - Output (`table_rows` / `SHOW HEAP HEADER` `Num_recs`, `count(*)` = 11 for both tables):

    | Step | `ta` (checkpoint in the window) | `tb` (control, no checkpoint) |
    |---|---|---|
    | Before compactdb: estimate / header | 16 / 15 | 16 / 15 |
    | After the reclaim and the abort: estimate / header | 11 / **15** (undo) | 11 / 16 (undo) |
    | After a clean restart: estimate / header | **15 / 15** | 11 / 11 |

  - Expected, by the PR's guarantee: 11 for both tables after the restart. Actual: `ta` = 15. The control `tb` = 11, which shows that `forget_written_estimates ()` covers the case with no checkpoint in the window. So the checkpoint in the window is what causes the divergence.
  - The `tb` header shows 16 after the abort because the checkpoint taken in `ta`'s window also wrote `tb`'s changed estimate. The server error log has no assert.
- **Attribution.**
  - The written baseline and step c are new in this PR, so the gap comes from this PR.
  - The delta narrowed R1 for compactdb, but the invalidation happens at reclaim time, while the event that reverts the header is the later undo.
  - This is not a regression against develop, where every such heap reads 0 after a restart.
- **Impact.**
  - Only the approximate count after a restart is affected: `cci_get_class_num_objs ()` with approximation, `information_schema.tables.table_rows`, and the optimizer's cardinality hint. The value loaded is the pre-compaction header hint.
  - There is no data, durability, recovery or HA effect.
  - It heals at the next DML on the class followed by a checkpoint or shutdown, or at the next exact count.
  - Reaching it takes a compactdb abort after the server reply, together with a checkpoint inside that window.
- **Suggested fix** (any one of these):
  - (a) Keep the rule simple. Under the latch, step c compares the estimates with `hdr->num_recs` / `hdr->recs_sumlen`, instead of trusting the baseline. The cost is one header latch per loaded heap per checkpoint. A read latch can come first, upgrading only on a mismatch.
  - (b) Forget at undo time: in the runtime rollback path for `RVHF_STATS` (the hook near log_manager.c:7968 runs only `heap_bestspace_feedback ()` today), find the resident bestspace by the header VPID and call `forget_written_estimates ()`.
  - (c) Make the forget sticky until T1 ends.
  - (d) If the narrow window is accepted, rewrite the comment at heap_file.c:6667–6669 so that it states the limit: "until the first checkpoint after the reclaim".

## Status of the previous findings

| ID | Previous state | State at `37718b5968` | Evidence |
|---|---|---|---|
| R1, exact count | Stale baseline after `heap_get_num_objects ()` | **Fixed.** `set_written_estimates (hdr->num_recs, hdr->recs_sumlen)` runs right after `set_estimates ()`, under the header write latch ([heap_file.c:10383–10385](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/heap_file.c#L10383-L10385)). The baseline takes the header values, not the estimates. That is correct: an insert that races in between leaves estimates ≠ baseline, so step c writes. | Level 5, `replay-r1` below. Level 3 from both reviewers. |
| R1, compactdb | Stale baseline after compactdb | **Fixed** when compactdb commits, and when it aborts with no checkpoint in between. The remaining window is C1. | Level 5 (`replay-r1` `tb`, `replay-c1` `tb` control) |
| R2, step a failure | Step c skipped after step a or `pin_all` failed | **Fixed.** `pin_all ()` runs unconditionally. Step a's error code is kept, step b is still skipped, and step c runs. A failing `pin_all` leaves `nullptr`/0, and `unpin_all ()` handles that. The optional part of R2 remains (unchanged, low): at shutdown, a busy file header still makes step c skip, with no retry. | Level 3, both reviewers |

**`replay-r1`** (coordinator, Level 5, head `37718b5968`, `debug_gcc`):

- Setup: `ta` and `tb` get 10 committed rows and 5 rolled-back rows, followed by a restart. Each table then has estimate 15 and `count(*)` 10.
- `ta` gets an exact count: `cubrid unloaddb -C -d -v --enhanced-estimates -i <ta only> --input-class-only`.
- `tb` gets `cubrid compactdb -C rv9014 dba.tb`, which commits.
- Then 5 rows go into each table, followed by a clean restart.

| Step | `ta` `table_rows` | `tb` `table_rows` | `count(*)` |
|---|---|---|---|
| After the restart | 15 | 15 | 10 / 10 |
| After the exact count / compactdb | 10 | 10 | 10 / 10 |
| After 5 more rows | 15 | 15 | 15 / 15 |
| After a clean restart | **15** (header `Num_recs` 15) | **15** (header 15) | 15 / 15 |

At `91bc5da78f` the stale baseline would have made both tables 10 in the last row: the estimates came back to the old baseline 15, so step c skipped. The author reports the same before/after result for `ta` in the PR description. This review did not build `91bc5da78f` again.

## Non-blocking notes

- **N1 (nit): `pin_all ()` OOM after a step a failure.** `pin_all ()` calls `er_set (ER_OUT_OF_VIRTUAL_MEMORY)`, which replaces step a's error message in the frame. The return code is still step a's. No caller reads `er_errid ()` there: `logpb_checkpoint ()` and `xboot_shutdown_server ()` use only the return code. This is cosmetic, in a double-failure case. Wrapping the call in `er_stack_push ()` / `er_stack_pop ()` when `error != NO_ERROR` would fix it, as `bestspace_registry::for_each ()` already does. Source: systems/storage reviewer F2, Level 3.
- **N2 (comment): two comments are stale.**
  - The member comment at [bestspace.hpp:496](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/storage/bestspace.hpp#L496) ("last given (heap_bestspace_checkpoint ())") and the comment at 444–445 name only `set_written_estimates ()` from step c.
  - With the delta, `heap_get_num_objects ()` also sets the baseline, and compactdb forgets it.

## Safety facts for the delta

| Behavior | Fact that makes it safe | Evidence |
|---|---|---|
| `forget_written_estimates ()` cannot interleave with step c | It runs under the header write latch, taken at heap_file.c:6541 and released at 6684 or on error. Step c re-checks under the same latch | Level 3, both reviewers |
| Every baseline writer is serialized with step c's latched re-check | The constructor, `heap_get_num_objects ()` and step c all set the baseline under the header write latch. Step c's unlatched pre-check can see only a consistent old pair or a mismatch, and a mismatch only leads to the latched re-check | Level 3 (concurrency/recovery reviewer SF3, SF4) |
| The sentinel cannot be hit by real estimates | `recs_num` is a sum of non-negative insert counts. Reaching `UINT64_MAX` would take about 1.8e19 records | Level 3, both reviewers |
| No other `RVHF_STATS` undo can revert the header under a held baseline | Every other logger runs in a sysop that ends before the header latch is released: heap_file.c 3568, 4063, 6786, 15116, 20618, 22985, 34791, 35532. 6034 is redo only. Rollback skips committed sysops | Level 3 (concurrency/recovery reviewer SF6, confirmed by the systems/storage reviewer) |
| Step c after a step a failure | Interrupts are off in the checkpoint. A quiesced file is refused by `begin_work ()`. A busy file header gives `pgptr == NULL` and a skip. Step a leaves no latch held. Step c's errors stay in its own `er_stack` frame | Level 3, systems/storage reviewer |
| WAL, recovery and HA | The delta adds no log record or image. Its changes are in-memory atomics only. No bestspace is loaded during recovery. A crash with T1 active undoes `RVHF_STATS` on disk, and the next load reads that header | Level 3; HA does not apply (no log, replication or on-disk format change) |
| Pin ownership | `pin_all ()` pins only after the malloc succeeds. `unpin_all ()` runs on every path and accepts `nullptr`/0 | Level 3 |

## Coverage and verification

Coverage: [pr-9014-review-delta-coverage.md](pr-9014-review-delta-coverage.md). Every changed path in the delta has an owner. The rest of the PR was covered by the previous review, and its safety facts were rechecked where the delta touches them.

Checks run, all at head `37718b5968`:

| Check | Command | Result |
|---|---|---|
| Build | `just configure-build-and-install`, preset `debug_gcc` | Passed, exit 0. No compiler warnings in the changed files |
| Static check of the delta | `cubrid-static-check 91bc5da78f… 37718b5968…` | Passed: 0 new cppcheck, clang-tidy (bugprone) or CPD items. No complexity flag (`xheap_reclaim_addresses` +3 lines, `heap_bestspace_checkpoint` +3) |
| Format | the `codestyle.sh` `indent` and `astyle` commands, on copies | Passed: no diff (systems/storage reviewer) |
| R1 replay (exact count, compactdb commit) | `replay-r1.sh` | Passed: 15/15 after the restart |
| C1 replay (compactdb abort after a checkpoint) | `replay-c1.sh` | C1 reproduced on `ta`. The control `tb` behaved correctly |
| First replay attempts (kept) | compactdb without `owner.` failed (exit 255). Without a resident bestspace, C1 could not occur | Inconclusive; superseded by the runs above |
| Unit tests (`-DUNIT_TESTS=ON`) | Not run | The delta does not touch them; the previous review built them |

Not covered:

- Release build, and standalone (SA) mode for C1.
- Whether an exact count (`UPDATE STATISTICS`) can run inside C1's window, given compactdb's X lock. This is the C1 variant in which an exact count, not a checkpoint, sets the baseline. Unverified.
- `91bc5da78f` was not rebuilt for an A/B run of R1.

## Unverified observations and dropped candidates

- **U1 (pre-existing, source only, outside this PR):** SA `compactdb` given a class list or an input file (`skip_phase3`) jumps to `clean` without committing phase 2 ([compactdb.c:311](https://github.com/CUBRID/cubrid/blob/37718b596812a1fc684ffc1f5f5bcfc9377b751c/src/executables/compactdb.c#L311)). With `commit_on_shutdown` false by default, its header-stat changes would then be rolled back. If true, this makes C1's rollback path routine in SA mode, but C1 needs a checkpoint and a resident bestspace inside the window as well. Level 2 (concurrency/recovery reviewer C2), not executed. A separate check on develop is suggested.
- Dropped by the concurrency/recovery reviewer:
  - A latch-free forget. Disproven by SF1.
  - Nested committed sysops reverting `num_recs`. Disproven: rollback skips committed sysops.
  - A step c header wait deadlocking with compactdb or the exact count. Disproven: `LOG_CS` is released before the checkpoint's bestspace pass.
  - A stale bestspace surviving heap reuse. Disproven: `bestspaces.destroy ()` runs before `heap_reuse ()`.
- Dropped by the systems/storage reviewer:
  - A pin leak or double free. Disproven.
  - An unbalanced `er_stack`. Disproven.
  - An interrupt in step a. Disproven: interrupts are off.
  - A reachable `(MAX, MAX)` estimate. Disproven.
  - A missing `<limits>` include or INDENT marker. Disproven: `bestspace.hpp:34` includes `<limits>`, and the formatter shows no diff.
- Duplicates: C1 = concurrency/recovery C1 = systems/storage F1. The two were reached independently by different models (opus and sonnet).

## Budget accounting

- Mode: bounded (the user set no absolute budget). No hard cap was enforced.
- Targets: concurrency/recovery about 25 min, systems/storage about 20 min, plus a coordinator reservation for the build, two replays and consolidation.
- Agents: 2, with no retries.
  - Concurrency/recovery: opus, about 144k subagent tokens, 8.3 min.
  - Systems/storage: sonnet, about 179k subagent tokens, 7.3 min.
- Both targets were met. Coordinator usage was not measured.

## Appendix: C1 replay script

```bash
#!/usr/bin/env bash
# C1: compactdb rolls back after a checkpoint step c ran in the window -> restart loads the pre-compaction header.
# ta: checkpoint inside the window. tb: same, no checkpoint (control for forget_written_estimates).
set -u
source /home/vimkim/gh/cb/CBRD-27761/.cub-workenv/env.sh   # head 37718b5968, debug_gcc
db=rv9014c
W=$(mktemp -d); cd "$W"
q() { csql -u dba -c "$1" $db; }
rows() { echo "--- $1"; q "select table_name, table_rows from information_schema.tables where table_name in ('ta','tb') order by 1";
         q "select 'ta', count(*) from ta union all select 'tb', count(*) from tb";
         for t in ta tb; do q "show heap header of $t"; done; }
mkdir db && (cd db && cubrid createdb --db-volume-size=64M --log-volume-size=64M $db en_US)
cubrid server start $db
for t in ta tb; do
  q "create table $t (a int, b varchar(20))"
  q "insert into $t select rownum, 'x' from db_class limit 10"
  printf "insert into $t select rownum+100, 'x' from db_class limit 5;\nrollback;\n" > ins.sql; csql -u dba --no-auto-commit -i ins.sql $db
done
cubrid server stop $db; cubrid server start $db
for t in ta tb; do q "insert into $t values (999, 'y')"; done      # makes the bestspace resident
rows "B2: estimate 16, count 11, header 15"
compact_abort() {  # $1 table, $2 yes/no checkpoint in the window
  local ck="shell true"
  [ "$2" = yes ] && ck="shell printf ';checkpoint\n' | csql --sysadm -u dba $db; sleep 3"
  gdb -q -batch -ex 'set breakpoint pending on' -ex 'set follow-fork-mode child' -ex 'break heap_reclaim_addresses' \
      -ex run -ex finish -ex "$ck" -ex 'kill' --args $CUBRID/bin/cubrid compactdb -C $db dba.$1
  sleep 3
}
compact_abort ta yes
compact_abort tb no
rows "C: after the compactdb abort"
cubrid server stop $db; cubrid server start $db
rows "E: after a clean restart (ta 15 = C1; tb 11)"
cubrid server stop $db; cubrid deletedb $db
```
