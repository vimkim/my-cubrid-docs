# Coverage: develop-merge delta of #8977 and #5484

One reviewer (the coordinator) owned every row. No shared challenge was assigned.

| Path | Invariant | Evidence | Result |
|---|---|---|---|
| `src/query/query_cl.c` | The removed reset has no remaining purpose, and no path keeps a stale mark | origin commit, trial automatic merge, symbol search, build, LOB probe | complete |
| `src/transaction/locator_cl.c` | The resolution keeps both sides | `git show --remerge-diff` | complete (source and build; no failed flush was run) |
| `src/transaction/locator_sr.c` | New LOB steps do not skip the clearing of the server mark | read of both merged functions | complete |
| `work_space.c`, `work_space.h`, `trigger_manager.c`, `execute_statement.c`, `execute_statement.h`, `flashback_cl.c` | The PR's change is the same on the new base | comparison of the PR diff on both bases | complete |
| Callers changed by develop | No new writer of the dirty flag, the trigger depth or the server mark | search of `6ec6ac955c..075eb7beb7` | complete |
| `cbrd_27922.sh`, `.c`, `.answer` | Unchanged, and pass on the merged head | blob IDs, local release run | complete |
| Recovery, HA, storage | Not affected by the delta | no hand edit in these paths | not applicable |
| All other PR hunks | See the [previous coverage](../code-review-pr8977-6f35395/coverage.md) | unchanged | covered earlier |
