# Coverage: code review of CUBRID/cubrid#8986 at `b5ba386` and CUBRID/cubrid-testcases-private-ex#5496 at `a1f99e0`

Engine snapshot: base `7ccb5bc867707a637f8bd82ea8dbf30522b3466f`, head `b5ba38616363d7141829ad31f313c2ca3ad461a1`.

TC snapshot: base `3b7d9d2075b008e37e34a3e0684921d0307afdeb`, head `a1f99e0df4295c5380f97432073e9f56053b654f`.

Reports: [engine](report.md) · [TC](../code-review-tc5496-a1f99e0/report.md).

| Path or invariant | Primary reviewer | Second check | Evidence | Result | Remaining action |
|---|---|---|---|---|---|
| `src/storage/file_io_backup.c` hunk 1 (L4765 `free_and_init`) | Systems (opus) | TC seat (sonnet, Q1) | Source path L4730–4766, level 3 | Safe; pointer `NULL` afterwards | none |
| `src/storage/file_io_backup.c` hunk 2 (L4833 `>= 0`, L4837 `free_and_init`) | Systems (opus) | TC seat (sonnet, Q1) | glibc probe (level 4); source path (level 3); head TC run (level 5 on the tested SA/CS paths) | Safe; reason shown and freed once per failure | none |
| asprintf failure contract (glibc 2.34) | Systems | TC seat | Standalone probe: −1, `*strp` unchanged | Never read on failure at head | none |
| Display safety (format string, buffer size) in SA and CS | Systems | TC seat | `file_io_backup.c:5301`, `network_cl.c:1484,1517`, probe with `%n%s` path | Safe | none |
| CS prompt protocol (DISPLAY_ONLY round-trip, disconnect) | Systems | TC seat | `network_cl.c:1620-1648`, `network_interface_sr.cpp` `xio_send_user_prompt_to_client`, L4621–4626 | Balanced; loop terminates on failure | none |
| Normal multi-volume path | Systems | TC seat | `vdes < 0` guard; `NULL_VOLDES` only failure value | Unchanged | none |
| Error message precision (exposed) | Systems | — | L370–375, L4832 (level 2) | Non-blocking note N1 | optional follow-up issue |
| Static analysis of the change | Coordinator | — | `cubrid-static-check`: 0 new cppcheck, clang-tidy or CPD issues | Clean | none |
| Build | Coordinator | — | `debug_gcc` head build, exit 0 | Pass | release build not rerun (author reports pass) |
| Recovery (WAL, undo/redo, crash) | not applicable | — | Hunks write no log or page data | n/a | none |
| HA (replication, protocol compatibility) | not applicable | — | No replication or format change; prompt path only | n/a | none |
| Concurrency | merged into Systems | — | Local pointer; one request thread sends prompts | n/a | none |
| `shell/_06_issues/_26_2h/cbrd_28535/cases/cbrd_28535.sh` (TC PR) | TC seat (sonnet) | Coordinator (runtime) | Manual rulebook check (the checker skips shell); engine trace; contained testkit run `[OK]`, verify 1/1 | Correct; non-blocking notes T1–T5 | retitle before merge (T1) |

## Shared challenge

The question went to the systems seat (opus) and the TC seat (sonnet), which answered independently. The question: is every path through the changed hunks memory-safe and display-safe in SA and CS, with no new double free, use-after-free, format-string issue, protocol stall or desync, or normal-path regression? Both answered yes, with matching safety facts. There is no disagreement.

## Not covered

- The TC run on base (the author reports NOK 2/2).
- Valgrind or ASan on the CUBRID binaries (the author reports clean results on head).
- A release build, a device destination, and a real disk-full failure. All of them reach the same changed branch.
