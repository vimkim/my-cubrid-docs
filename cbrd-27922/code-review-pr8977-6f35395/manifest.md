# Manifest: delta review of #8977 and #5484

- **Request.** PR review batch of 2026-12-16, delta review of both PRs. Reviewer account: vimkim. Snapshot: 2026-12-16 (KST).
- **Engine.** CUBRID/cubrid#8977 by hornetmj.
  - Base and merge base `6ec6ac955c53ef60bc93dac01907b5c3b8285a99`, head `6f35395b29631eba76798fc65be19244407fce18`, earlier head `748a332fd2ad31766159fc52755394bee5e47eac`.
  - `git diff 6ec6ac955c53ef60bc93dac01907b5c3b8285a99 6f35395b29631eba76798fc65be19244407fce18`: 9 files, +85/-55, sha256 `d12b4c6d56b0c05ea2bf9861d8d0bbd532f8ce06191fe1a8ad2c2ad11d68e396`.
- **TC.** CUBRID/cubrid-testcases-private-ex#5484.
  - Base and merge base `b5658520dcbb0bceba61d2b034432a41b043c96f`, head `43753c706e8ecdec9bf41630ac7071ca537915bd`, earlier head `5054c9abef71bc901653ed11c2dd3cec49c2b8bc`.
  - 3 added files, +307.
- **Reviewers.** The coordinator alone (Claude Opus 5.5). The delta is +9/-3 lines in the engine and one revision of the TC, so separate specialists would have repeated the earlier review.
- **Budget.** Bounded mode, no hard cap, no usage telemetry.
- **Runtime.** Release GCC build in its own install prefix, at most 12 jobs. The TC ran in a contained copy. The flashback probe used its own database and port, both removed afterwards.
- **Specification.** The PR descriptions and the earlier report. The JIRA issue was not fetched.
