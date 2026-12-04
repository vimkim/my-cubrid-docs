# Handoff — CUBRID/cubrid#8963 (CBRD-27350) code review

1. **Goal and stop reason.**
   - Goal: the `cubrid-pr-flow` self-review (attempt 1) of the pinned head.
   - The review finished with `changes-required`. Every blocking change is in CUBRID/cubrid-testcases-private-ex `tc/pr-8963`; the engine source needs no change.
   - A delta review is required after fixes land.
2. **Identity.**
   - PR: https://github.com/CUBRID/cubrid/pull/8963.
   - Comparison: merge base to head. Base and merge base `a76b0c0f689b3148eb70d63901817872bfbdd3ce`; head `179ecf35a19b2ee9cdfc90eee8f3d83e6928879b`.
   - TC head `fc37d6c55af2b8ed96d5375a2f11378fd030e5cd` (private-ex), `df5252a0370d5380dd72eb720b2c7b25da3e86ae` (cubrid-testcases).
3. **Locations.** Run directory `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8963-179ecf35a1/` (`report.md`, `coverage.md`, `manifest.md`, `evidence/`). The published report is in my-cubrid-docs `cbrd-27350/code-review-pr8963-179ecf3/`.
4. **Findings.** All are confirmed; none is unproven.
   - F1 [P2]: `cbrd_20644` fails 4/15 (level 5).
   - F2 [P2, rulebook]: command substitutions in `[ ]` in `cbrd_27350.sh` (lines 148, 170, 188, 201).
   - F3 [P2, rulebook]: TC PR #5470 is missing the release-build result, the answer-file change rationale and the uncovered acceptance criterion.
   - M1 and M2 [P3]: not blocking.
5. **Remaining scope.**
   - The delta of the `tc/pr-8963` fix commits.
   - If the engine head moves, its delta, with the totals, labels and wire invariants rechecked.
6. **Next commands.**
   - From the review worktree `/home/vimkim/gh/cb/CBRD-27350-pr-8963`, with the install already at `179ecf3`:
     - `direnv exec . bash evidence/run-shell-case.sh <name> <tc-case-dir>` for `cbrd_20644`, `cbrd_27350` and `issue_11161_volume`, against the updated TC checkout.
     - The script refuses an existing attempt directory under `$HOME/tk/r8963-<name>`, so use new names.
   - Rerun `cubrid-tc-rules-check --repo <private-ex checkout> --pr 8963 --base origin/develop --fetch`.
7. **Budget.** This snapshot's envelope is spent. A delta review is a new allocation: one coordinator plus at most one reviewer if the engine changes.
8. **Proposed assignments.**
   - The coordinator replays the three TCs on the new TC head and confirms 15/15, 7/7 and 15/15 OK.
   - Read the F2 diff.
   - Confirm that the TC PR body has release and debug results, the answer-change rationale and the acceptance-criteria note.
9. **Finish conditions.**
   - All three TCs pass at the pinned TC head, on debug, and on release as the author reports.
   - F2 and F3 are resolved.
   - CI `test_shell` shows no `cbrd_20644` failure.

Resume request: "Run `cubrid-code-review` as a delta review of CUBRID/cubrid#8963 from head 179ecf35a19b2ee9cdfc90eee8f3d83e6928879b, using the manifest `/home/vimkim/.local/state/cubrid-code-review/runs/pr-8963-179ecf35a1/manifest.md`. Verify F1, F2 and F3 are resolved."
