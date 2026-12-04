# Manifest: CUBRID PR #8952 review

| Field | Value |
| --- | --- |
| Repository | CUBRID/cubrid |
| Request | `cubrid-code-review` of PR #8952 (CBRD-28522), attempt 1, driven by `cubrid-pr-flow` |
| Comparison mode | PR: merge base → head |
| Base (develop) | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Head | `529115135b1a1011a0defc179fe66522a72a1b56` |
| Merge base | `64f49d205457b91858c125c99513f1e372ef15ef` |
| Patch sha256 | `e561f4da997d548897805c28108805b3985dcbc45fcd0b079d837d650b1f1657` |
| Command | `git diff 64f49d205457b91858c125c99513f1e372ef15ef 529115135b1a1011a0defc179fe66522a72a1b56` |
| Snapshot time | 2026-12-04 (Asia/Seoul) |
| Changed paths | `unit_tests/oos/CMakeLists.txt` (+19/−2). No renames, deletions, submodules, or binaries |
| Policies / specs | Root `AGENTS.md`, `unit_tests/oos/AGENTS.md`, CBRD-28522 (JIRA), personal CUBRID policy; TC rulebooks `sql/AGENTS.md`, `sql/rules/*.md` |
| Linked TC PRs | cubrid-testcases#4730 (`18e6f843edd493d2d83c164b17b334227bdee1b7`), cubrid-testcases-private-ex#5459 (`a8c6847318fe2d1aa60bbd3b6154250de580f1a6`) |
| Budget mode | Bounded (no absolute budget given); no hard cap enforced |
| Envelope | Coordinator only; 0 reviewer agents (one-file CMake change) |
| Verification resources | Author worktree debug_gcc build (read-only use of binary, serial ctest against the worktree's own scratch install and DB) |
| Report writer | Coordinator |
