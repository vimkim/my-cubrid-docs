# Manifest: PR #8845 review, attempt 2

- **Repository:** `CUBRID/cubrid`, [PR #8845](https://github.com/CUBRID/cubrid/pull/8845) (CBRD-27924), author vimkim, draft, base `develop`.
- **Request:** `cubrid-pr-flow` self-review, attempt 2. Verify the attempt-1 blocking defect is fixed, check the delta for regressions, publish to `my-cubrid-docs/main`, post a Korean summary, write `verdict.json`, run `review-complete`.
- **Comparison:** merge base to head. `git diff 7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5 24d9de4fde4b58e5eb0412c5f9eea17adae2940a`
  - base (develop at snapshot) = merge base `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`
  - head `24d9de4fde4b58e5eb0412c5f9eea17adae2940a`
  - previous reviewed head `e6cea5272c7e6d8d93b0dbd68c46bd37056f2537`; delta `git diff e6cea5272c… 24d9de4fde…`
  - `patch.diff` sha256 `44f054d693a7a2e61e45f526618d7888ee5bc228c87e529f31c2292af18e0507`; `delta.diff` sha256 `efbc0a21d7bd89d1b564d9c4e62be31cb1d539da38b89fb56924681607481f54`
  - Changed paths (full PR): `src/executables/compactdb.c`, `src/storage/compactdb_sr.c`, `src/storage/heap_file.c`, `src/transaction/boot_sr.h`. Delta: the first two only.
- **Snapshot time:** 2026-11-30 ~23:45 KST.
- **Policy and specs:** `~/gh/cb/CBRD-27924/AGENTS.md`, `~/my-cubrid/CUBRID.md`, prior report `~/.local/state/cubrid-code-review/runs/pr-8845-e6cea5272c/report.md`.
- **Source:** `~/gh/cb/CBRD-27924` (author worktree, clean at head; read-only).
- **Build:** `just build-and-install` in the author worktree compiled the head (`coordinator/build.log`); install into the shared prefix was refused (author's `cub_master` running), so `cmake --install build_preset_debug_gcc --prefix <scratchpad>/inst-24d9de4`; probes run through `coordinator/env.sh`.
- **Budget:** bounded mode, no explicit user limit, no hard cap enforced. Envelope: 2 reviewers + coordinator. Targets: recovery/OOS ~40 min (checkpoint 30), systems ~30 min (checkpoint 20); coordinator reservation for F1 replay, replay of any candidate, adjudication, publication. Telemetry: account usage indicators only; per-agent attribution unavailable.
- **Agents:**

| Seat | Model | Scope | Report path (writer) |
|---|---|---|---|
| R1 recovery + OOS (+ concurrency) | opus | per-row sysop: abort, attach, postpone skip, sysop balance, restart, OOS publication reset | `reviewer-recovery-oos/report.md` (coordinator saves verbatim) |
| R2 systems | sonnet | F1 `not_check_fk`, F2 per-class count, F3 init, includes/guards, error-path contract, PE-1 | `reviewer-systems/report.md` (coordinator saves verbatim) |

- **Shared question (R1 + R2):** does a failed row's aborted sysop leave row, OOS chains and index entries unchanged, with no postpone from it running at commit, and is the sysop stack balanced on every error return?
- **Not applicable:** HA (SA-only path, no replication log; unchanged from attempt 1), storage/performance (delta adds one sysop per row; F5 unchanged).
- **Verification ownership:** coordinator replays F1 (`coordinator/replay-r1-a2.txt`); reviewers use separate `CUBRID_DATABASES` dirs and DB name prefixes (`rvrec`, `rvsys`).
