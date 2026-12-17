# Coverage: CUBRID/cubrid#9305 attempt 2 at dbb0e0042f0ea5aab62fc6467effde50cc0575dc

| Path / invariant | Owner (model) | Invariant | Evidence (level) | Result | Remaining |
|---|---|---|---|---|---|
| `network_interface_sr.cpp` `sfile_tracker_dump_file_list` | coordinator + delta reviewer (sonnet), independent | reply layout matches client; error packet consumed; no leak on the error branch | source (3), compile (4) | cleared | runtime replay not run |
| Client `file_dump_file_list` / `net_client_request_recv_stream` (unchanged) | coordinator + delta reviewer | healthy path returns NO_ERROR; base mismatch removed | source (3) | cleared; D2-2 informational | none |
| `util_cs.c` `cleanfiledb` default and `-l` | coordinator + delta reviewer | error printed; `db_shutdown`; output file closed; exit failure; no spurious failure in a healthy run | source (3), compile (4) | cleared; D2-1 SA partial output | none |
| `file_io_backup.c` comment | coordinator | comment only | diff (2) | M4 closed | none |
| SA mode `-S` | delta reviewer | error propagates | source (2-3) | cleared | none |
| Protocol compatibility | delta reviewer | version handshake and request consumers | source (2) | single consumer; mixed builds undocumented | none |
| Rest of the PR (helper, unit test, `file_manager.c`, backup/restore code) | round 1 (systems opus, filetracker sonnet, backup opus) | see round-1 coverage | round-1 evidence (unchanged inputs) | carried | none |
| Merge with develop | coordinator | conflicts | `git merge-tree` (4) | `unit_tests/AGENTS.md` conflict | rebase |
| TC PRs #5170, #5916 | coordinator | rulebook | checker PASS (4), 0 files | N/A | none |
