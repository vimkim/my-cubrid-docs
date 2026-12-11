# Handoff — CUBRID/cubrid#8914 review (CBRD-27892)

1. **Goal and stop reason.** First full review of engine #8914 and TC #5397. The review stopped with one material unverified risk (U1). Its decisive replay needs a head debug build, and the user forbade local compilation on 2026-12-11 during host recovery.

2. **Identity.**
   - Engine: CUBRID/cubrid#8914, base and merge base `bb59e59b4f2906847434e6340507b5b8185ca310`, head `3afbd7dbb4caca8eb44755a009ca82c2d128ca32`.
   - TC: CUBRID/cubrid-testcases-private-ex#5397, base `05b671881fd165791ab747b415bc8a94c08591c7`, head `bf4c057d2fc083fe83527f8b6ee124a556330430`.

3. **Artifacts.**
   - `report.md`, `coverage.md`, `manifest.md`, `reviewers/*.md` and `evidence/` next to this file.
   - The local run directory is `~/.local/state/cubrid-code-review/runs/pr-8914-3afbd7dbb4`.

4. **Open items.**
   - U1 (proposed P1): decache use-after-free in `obt_apply_assignments`. Evidence level 3 on head; preconditions at level 4 on base-equivalent `1a586da`.
   - N1: pre-existing CBRD-28725. Merge order with #8851.
   - N2: source-only gap in the relocation invariant.
   - P3 items N3-N10 and T1-T6.

5. **Remaining scope.**
   - U1 replay on head.
   - On whatever new head the author pushes, revisit:
     - `locator_mflush`;
     - every caller that holds a raw MOBJ across a flush: `obt_apply_assignments`, `obj_*`, `locator_lock_nested`.

6. **Next commands.** Build head 3afbd7d (or the fixed head) with the debug preset when the host allows it. Then run `evidence/probe-cf1/u1.sql` and `u2.sql` in SA or CS mode, under valgrind or under gdb with `break object_template.c:2563` printing `mobj`, `object->object` and `object->decached`.
   - Expected values: `(1,10,0)` and `(2,10,1)`.
   - The defect is confirmed if valgrind reports an invalid write, or if `mobj != object->object`.

7. **Budget.** The original allocation is consumed. A delta review needs a new allocation: one focused concurrency/systems seat plus a coordinator replay.

8. **Proposed assignment.** One reviewer verifies the U1 fix: re-derive `mobj` or pin across the BEFORE trigger. Check `obj_set_att`/`db_put` double templates as well. Done when a head replay of the probe passes without valgrind errors, and a TC case exists.

9. **Finish conditions.**
   - U1 is fixed and replayed, or refuted by a replay.
   - The TC title is fixed (T1).
   - The formal review is re-evaluated on the new head.

Resume request: run `cubrid-code-review` for CUBRID/cubrid#8914 as a delta review from manifest `cbrd-27892/code-review-pr8914-3afbd7d/manifest.md`, pinned base `bb59e59b`, head `3afbd7d` → new head, unresolved ID U1.
