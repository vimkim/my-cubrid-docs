# Coverage: CUBRID/cubrid#8850 @ b12b92e33cd5 (merge base 09a34bf50ca3) + TC #5289 @ fc7ecc5af891

Delta re-review by the coordinator. The full specialist coverage at `647a0db69ea0` is in [../code-review-pr8850-647a0db/coverage.md](../code-review-pr8850-647a0db/coverage.md). The code of all four hunks is unchanged since then, so those rows still apply.

| Path / invariant | Owner | Evidence | Result | Remaining |
|---|---|---|---|---|
| network_sr.c `net_server_active_workers` (close waits on `has_working_task()`) | coordinator (delta) | L2: `git diff 647a0db 1b7867db6` has no change here; previous L3 rows hold | unchanged, no defect | none |
| server_support.c `css_server_task::execute` (request before decrement) | coordinator | L2: comment-only delta; author's reason for per-task request checked against the code | N-2 resolved (reason correct) | none |
| connection_support.cpp `end_working_task` assert | coordinator | unchanged | no defect | none |
| log_manager.c `cdc_make_loginfo` early return | coordinator | L2: comment-only delta | N-1 resolved | none |
| Develop merge `26c69b7c6..09a34bf50` vs the fix's invariant (free/reuse only at count 0; migration; CDC wait) | coordinator | L2: [evidence/develop-merge-impact.txt](evidence/develop-merge-impact.txt) | no interaction (CBRD-28270 = placement policy only) | none |
| TC `cbrd_28464.sh`/`.c`: discrimination of hunk 4 | coordinator | L2 + author runs (base NOK 1 2 3, head OK) | yes | none |
| TC: discrimination of hunks 1–3 (the reported race, A/C 1–3) | coordinator | L3 source, [evidence/tc-race-coverage-source.txt](evidence/tc-race-coverage-source.txt) | not reached; a hunk-4-only build passes | optional: extend TC or state A/C gap in TC PR |
| TC rulebook conformance (shell/AGENTS.md, rules/*) | coordinator | read at TC head `fc7ecc5`; Jira type Correct Error | TR-1..TR-7 deviations | author |

## Shared challenge question
None this round. The delta is comment-only, and no new boundary risk was found. The previous SQ1 result (opus and sonnet, independent) stands.

## Not applicable
Recovery, storage I/O, HA: same reasons as the previous coverage (no WAL, page, or replication change). The merged develop code adds a deferred restart checkpoint in log_manager.c. It is unrelated to the PR's hunks and was not reviewed here.

## Not run
Local build, focused shell TC run, and a hunk-4-only variant run. The shared AI slot was asked to avoid builds and long tests. CI statuses at the head cover the builds and suites.
