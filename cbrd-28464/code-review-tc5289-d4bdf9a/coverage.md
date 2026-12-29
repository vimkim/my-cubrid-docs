# Coverage: CUBRID/cubrid-testcases-private-ex#5289 @ d4bdf9a297a8

Merge base `7256a6b198b8`. All rows were reviewed by the coordinator.

| Path or invariant | Evidence | Result | Remaining |
|---|---|---|---|
| `cbrd_28464.c`: timer, return codes, item cleanup | Source read against `src/api/cubrid_log.c` and `cubrid_log.h` at engine `9af9ffc56ec0`; run | No defect | None |
| `cbrd_28464.sh`: rounds, waits, verdicts, abort path, cleanup | Source read against `shell/rules/writing-rules.md` and `test-perspectives.md`; run | No defect; note N-2 | None |
| Detects the missing fix | Run at engine `6626f31b3b82` | NOK in rounds 1 2 3, as intended | None |
| Passes with the fix | 3 unmodified runs and 2 probe runs at engine `9af9ffc56ec0` | OK 2/2 each | None |
| Rulebook form and PR metadata | `cubrid-tc-rules-check`; PR title and body read | 0 errors; note N-1 | None |
| Answer files, `_25_unstable` moves | None in this change | Not applicable | None |
| Storage, recovery, HA | The change contains only a TC | Not applicable | None |
| Shared second challenge | Not assigned: one 83-line TC, settled by execution | Not applicable | None |
| Release build | Not run | Limit recorded in the report | Optional |
