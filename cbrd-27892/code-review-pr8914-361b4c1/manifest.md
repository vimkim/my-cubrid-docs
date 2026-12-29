# Review Manifest: CUBRID/cubrid#8914 + CUBRID/cubrid-testcases-private-ex#5397 (CBRD-27892) at 361b4c1203

- **Request:** re-review of the engine PR and its paired TC PR, after `CHANGES_REQUESTED` (F1) at `f1d8dd7a6c`.
- **Comparison mode:** PR merge base to head, reviewed as a delta from the last reviewed head.
- **Engine base = merge base:** `d0f62c4400d4cb86b3452bd186981f89012cc2de` (`develop`)
- **Engine head:** `361b4c120330a66f9a0d7b0462ef992e47e3186b`
- **Engine comparison:** `git diff d0f62c4400d4cb86b3452bd186981f89012cc2de 361b4c120330a66f9a0d7b0462ef992e47e3186b` (20 files, +1094 / -95; SHA-256 `f681ba4788c6dcfe8ad92461b215332a6c62f0e3590210e2a54ccd9928f91538`)
- **Previous engine snapshot:** base `60f8fbe6a6638e51792b55a6ad44fd1ddc51afe7`, head `f1d8dd7a6ccd7a5ce5d8298dbe6ba87d680fb7d1`
- **Author delta:** `c9af6d1081`, `6451469cb3` (`object_template.c`, `locator_cl.c`), and two develop merges (`e66725b76f`, `361b4c1203`) without conflict resolution (`git show --remerge-diff` is empty for both)
- **TC base / head:** `05f68e76e0b0d873091ce622e08023c9b168b279` / `b32e89cf2c9379b2091dde16c49f29f8830bd781` (1 file, +382)
- **Snapshot time:** 2026-12-29T12:16Z
- **Source worktrees (read-only):** `/home/vimkim/gh/cb/CBRD-27892`, `/home/vimkim/gh/cubrid-testcases-private-ex/CBRD-27892`

## Policies

`/home/vimkim/my-cubrid/CUBRID.md`, the worktree's root `AGENTS.md`, the `cubrid-code-review` skill and its references, `cubrid-common` (vimkim profile). Prior artifacts: `cbrd-27892/code-review-pr8914-f1d8dd7a6c/` in `my-cubrid-docs`.

## Budget

Bounded mode. No explicit limit was supplied and no hard cap is enforced, so overshoot is possible. Two specialist seats (target about 60 tool calls each) follow the previous handoff's focused allocation plus one seat for the interaction with merged develop changes. The rest of the envelope is reserved for the coordinator: build, CS-mode replays, the TC run, adjudication and publication.

| Role | Model | Scope | Report |
|---|---|---|---|
| Concurrency and workspace | opus | F1 / CF-2 / CF-3 fixes: `locator_cl.c`, `object_template.c` | `reviewer-concurrency/report.md` (saved by the coordinator) |
| Recovery and LOB lifecycle | sonnet | Interaction of the PR with merged #9462, #9502, #9532; shared question Q1 | `reviewer-recovery/report.md` (saved by the coordinator) |
| Testcase, standards, HA / protocol carry-over | coordinator | TC PR, documented standards, unchanged files | `report.md` |

## Run record

- Both reviewers finished. The coordinator saved each returned text verbatim: [concurrency](reviewers/concurrency.md), [recovery](reviewers/recovery.md).
- Builds: head `11.5.0.3828-361b4c1` and base control `11.5.0.3780-d0f62c4`, both `debug_gcc`, separate worktrees and install prefixes.
- The PR heads and bases were unchanged when rechecked before publication.
