# Manifest: develop-merge delta of #8977 and #5484

- **Request.** PR review batch of 2026-12-16, second delta review of both PRs. Reviewer account: vimkim. Snapshot: 2026-12-16 (KST).
- **Engine.** CUBRID/cubrid#8977 by hornetmj.
  - Base and merge base `075eb7beb7b5dcd783d8fe1c84b5d7bac547896b`, head `8e0106226af64135b200cde02d9036c6281027dc`, earlier head `6f35395b29631eba76798fc65be19244407fce18`.
  - `git diff 075eb7beb7b5dcd783d8fe1c84b5d7bac547896b 8e0106226af64135b200cde02d9036c6281027dc`: 9 files, +85/-55, sha256 `be9206291f109cad1884840ca585a3e5875009dedd0f7880e12d0da077a54543`.
- **TC.** CUBRID/cubrid-testcases-private-ex#5484.
  - Base and merge base `07b78895946c453b87ed6b28fece68a572a6dda1`, head `b6ff6f389bc1d05b5345a47efbed5be6ee8923a7`, earlier head `43753c706e8ecdec9bf41630ac7071ca537915bd`.
  - 3 added files, unchanged from the earlier head.
- **Reviewers.** The coordinator alone (Claude Opus 5.5). The delta is two hand edits in one merge commit, so separate specialists would have repeated the earlier reviews.
- **Budget.** Bounded mode, no hard cap, no usage telemetry.
- **Runtime.** Release GCC build in its own install prefix, 12 jobs. The TC ran in a contained copy. The two probes used their own databases and port, removed afterwards.
- **Specification.** The PR descriptions and the earlier reports. The JIRA issue was not fetched.
