# Code review: CUBRID/cubrid PR #8844 (CBRD-28051) at head fe04a2e1a4 (minor-verification round)

- **Goal:** `cubrid-pr-flow` Option-A minor/Greptile cleanup verification for Draft PR [#8844](https://github.com/CUBRID/cubrid/pull/8844). Compared with the [attempt-3 report](../code-review-pr8844-7bcd434/report.md), this round checks that the cleanup commit introduces no P0/P1/P2 regression and that it fixes the carried-over P3.
- **Most consequential result:** commit `fe04a2e1a4` fixes **F-D1**, the last confirmed defect, which Greptile had also flagged. A DROP rejected by the subclass check now frees `template_`; a gdb trace shows the free, and the next DROP reuses the same address. The two-line change introduces no regression: the F-C1/F-C2 and DROP-unwind replays match attempt 3 exactly, `checkdb` passes, and the OOS SQL and workspace ctests pass 32/32. **No confirmed defect remains.**

| Field | Value |
|---|---|
| Repository | CUBRID/cubrid |
| PR | #8844, Draft, author `vimkim`, base `develop` |
| Base (PR base ref) | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| Head | `fe04a2e1a40196a048a062b4a98bcfada99a3d64` |
| Merge base | `26c69b7c6962fc56f69a7273a6b2fb225e1a030e` |
| Previous reviewed head | `7bcd43425574f35798c8288a666f85b19d6f6932` (parent of the head) |
| PR comparison | `git diff 26c69b7c6962fc56f69a7273a6b2fb225e1a030e fe04a2e1a40196a048a062b4a98bcfada99a3d64`: 9 files, +298/−29, sha256 `80b5e6dc0cc70b842546b8707856597db303f7a608bd4740ce091a9f1cd1f5e6` |
| Incremental comparison (reviewed first) | `git diff 7bcd43425574f35798c8288a666f85b19d6f6932 fe04a2e1a40196a048a062b4a98bcfada99a3d64`: `src/object/schema_manager.c` only, +2, sha256 `9fc33d3bc062b9b00c0f9aa1e46442e425a45d1ba91b6dc9b047efb6e9a51d0b` |
| Snapshot | 2026-12-01 KST. PR head and base were rechecked as unchanged before publication. |
| Review mode | `cubrid-code-review`, minor-verification round, coordinator only (0 reviewer agents; reason below) |

## Verdict and follow-up

- **Verdict:** `no-confirmed-findings`. No confirmed defect remains in the reviewed scope, and the planned coverage for this round is complete. This does not by itself establish that the PR is safe to merge; CI and the TC Merge Gate are separate.
- **Follow-up review required:** **no**.
- **Findings by severity:** P0 0, P1 0, P2 0, P3 0.

## Incremental change

`sm_delete_class_mop` (`src/object/schema_manager.c`) now calls `classobj_free_template (template_)` before `goto end` in two places:
- the branch where `flatten_subclasses` or the new `check_min_record_size_of_subclasses` fails ([L13984](https://github.com/CUBRID/cubrid/blob/fe04a2e1a40196a048a062b4a98bcfada99a3d64/src/object/schema_manager.c#L13984)). This is the F-D1 fix.
- the existing branch where `locator_flush_all_instances` or `vid_flush_all_instances` fails ([L14020](https://github.com/CUBRID/cubrid/blob/fe04a2e1a40196a048a062b4a98bcfada99a3d64/src/object/schema_manager.c#L14020)). This is a pre-existing leak, fixed in the same commit.

## Safety facts

| Fact | Evidence |
|---|---|
| Each new free is the only free of `template_` on its path | The `template_` frees in `sm_delete_class_mop` are at L13959 and L13968 (the lock failures), L13984 and L14020 (new), and L14108 (success). Every free is followed immediately by `goto end` or by the end of the success path. `end:` does not free `template_`, and no code after `end:` reads it. Level 2. |
| `template_` is not owned or retained elsewhere | `lock_subclasses` and `lock_subclasses_internal` use `def` only for an `ER_SM_CYCLE_DETECTED` message (schema_manager.c:12760-12830). `flatten_subclasses` builds its own `utemplate` for each subclass, and `abort_subclasses` frees only `class_->new_` (L12961-12970). So freeing `template_` cannot free or invalidate a subclass template. Level 2. |
| Runtime: the template is freed exactly once on rejection | gdb trace ([replay/leak2.gdb.out](replay/leak2.gdb.out)): `MAKE template_=0x555555648fd0` → `REJECT … error=-1426` → `FREE 0x555555649140` (the subclass `new_`) → `FREE 0x555555648fd0`. The second rejected DROP then gets the same address (`MAKE template_=0x555555648fd0`), so the block went back to `Template_area`. Neither the debug build's area allocator nor the process reported a double free. Level 5. |
| No behavior change in the DROP rejection or unwind | [replay/fc1_fc2](replay/fc1_fc2.out) and [replay/drop_unwind](replay/drop_unwind.out) (with [drop_unwind2](replay/drop_unwind2.out), `--no-auto-commit`) give output byte-identical to attempt 3 (matching md5 of the result lines). The rows, supers, PK, trigger, FK and auto-increment serial all survive a rejected `DROP … CASCADE CONSTRAINTS`. `cubrid checkdb -S` returns exit 0. Level 5. |
| The flush-failure branch | Not exercised: it needs an I/O or space failure during the flush. The source argument is the same as for the first branch (S1, S2). Level 2. |

## Coverage and verification

See [coverage.md](coverage.md). Checks at `fe04a2e1a4` (`debug_gcc`, 16K page, `csql -S` on a fresh `revdb4`):

| Check | Result |
|---|---|
| Build and install (`just build-and-install-wait`) | Passed, exit 0, no warning in `schema_manager.c`. The first two install attempts were deferred by a `cub_master` orphaned by attempt 3's ctest run (its own `CUBRID_TMP`). The coordinator stopped it with `cubrid service stop` under that `CUBRID_TMP` before installing. |
| F-D1 gdb trace ([replay/leak2.gdb](replay/leak2.gdb), [leak2.gdb.out](replay/leak2.gdb.out)) | Fixed |
| F-C1/F-C2 and DROP unwind replays | Identical to attempt 3 |
| `cubrid checkdb -S revdb4` | Exit 0 |
| `ctest -R "oos_sql_\|oos_workspace"` ([replay/ctest-oos.out](replay/ctest-oos.out)) | 32/32 passed |

**Not rerun this round:** the full ctest suite, the threshold differential and the diamond scan. The delta does not touch `execute_schema.c` or the size computation, and attempt 3 covered them at the parent commit.

**Not run at all:** client/server mode, the testcase SQL suite, HA, page sizes other than 16K, and a failure injected into the flush-failure branch.

**Why no reviewer agents:** the delta is two identical cleanup calls in one function. The ownership question was settled by reading three functions and by the gdb trace. Adding a reviewer would not have reduced the remaining uncertainty.

## Remaining non-blocking notes (carried over, not defects)

1. A DROP rejected by the subclass check reports -1426 as "Cannot define class <subclass> …". The wording may confuse a user who issued only a DROP.
2. No engine regression test covers the DROP-time subclass check, the self-reference size count, the diamond single scan, or the `ADD COLUMN` check-only decision at T=0 and T=max. The replay SQL from attempts 2 and 3 can serve as their basis.

**Pre-existing, not attributable to this PR:** later error exits in the critical section of `sm_delete_class_mop` still `goto end` without freeing `template_`. These are `update_supers_drop`, `update_subclasses`, `transfer_disk_structures`, `remove_class_triggers`, the auth and privilege calls, and `locator_remove_class`, at L14029-14100. Their own comment says the transaction must abort, and this PR's check does not reach them. They are unchanged from `develop`.

## Budget accounting

- **Mode:** bounded (the default). No hard cap was enforced.
- **Agents:** none; the coordinator only.
- **Work:** one incremental build with two deferred install retries, one gdb trace, four replay runs, one `checkdb` and one ctest subset.
- **Usage:** no usage telemetry was available.

## Artifacts

- **Published with this report:** [coverage.md](coverage.md), [manifest.md](manifest.md) and [replay/](replay/).
- **Local run directory:** `~/.local/state/cubrid-code-review/runs/pr-8844-fe04a2e1a4-a3/`.
