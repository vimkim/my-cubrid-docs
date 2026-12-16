# Coverage: delta review of #8977 and #5484

One reviewer (the coordinator) owned every row. No shared challenge was assigned; the earlier review ran one on the central question.

| Path | Invariant | Evidence | Result |
|---|---|---|---|
| `src/transaction/flashback_cl.c` | An unknown DML type stops with an error and prints no SQL | gdb run on the release build: control, -1, 6 | complete |
| `src/object/work_space.h` | The comment matches every writer of the dirty flag | search of all writers and callers | complete |
| Develop merge: `heap_file.c`, `locator_sr.c`, `log_manager.c`, `flashback.c` | The supplemental record still takes the bit of its own object | source path | complete |
| Develop merge: `trigger_manager.c`, `work_space.c`, `locator_cl.c`, `execute_statement.c` | Trigger depth and dirty transitions are unchanged | diff and symbol search | complete |
| `cbrd_27922.sh`, `.c`, `.answer` | The TC checks values, retries a timeout, and cleans its files | local release run, CI optdebug run, client API source | complete |
| Merge with current `develop` | The resolution keeps both sides | trial merge | conflict reported; not built |
| Recovery, HA, storage | Not affected by the delta | no changed code in these paths | not applicable |
| All other PR hunks | See the [earlier coverage](../code-review-pr8977-748a332/coverage.md) | unchanged by the delta | covered earlier |
