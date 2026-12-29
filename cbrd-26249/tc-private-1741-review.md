# Testcase Review — CUBRID/cubrid-testcases-private#1741 (`CBRD-26249`) at `bcf02c0640b9`

- **Review date (`Asia/Seoul`):** 2026-12-29
- **Repository / PR:** [CUBRID/cubrid-testcases-private#1741](https://github.com/CUBRID/cubrid-testcases-private/pull/1741) — `[CBRD-26249] Add the delvoldb line to the bug_xdbms2525 answer` (author: `hornetmj`)
- **Engine PR:** [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) at `9e50c15c37774b423517805c5afa51c8737f2b49`
- **Sibling TC PR:** [CUBRID/cubrid-testcases-private-ex#4918](https://github.com/CUBRID/cubrid-testcases-private-ex/pull/4918) (updates `shell/_06_issues/_15_1h/bug_bts_15912/cases/cubrid.answer`)
- **Verdict:** **`no-confirmed-findings`**. **`Follow-up review required: no`**. Formal GitHub review: **`APPROVE`**.

**Main result.** This 1-line `.answer` update is accurate and justified by `CUBRID/cubrid#8544`. It inserts `    delvoldb` right after `    deletedb` in [`HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer`](https://github.com/CUBRID/cubrid-testcases-private/blob/bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1/HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer#L19-L25), matching the exact utility list output produced by `util_service_usage()` and `msg/en_US.utf8/utils.msg` message `23` (`MSGCAT_UTIL_GENERIC_CUBRID_USAGE`) in engine PR `#8544` (`9e50c15c37774b423517805c5afa51c8737f2b49`) byte-for-byte. Zero confirmed defects (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0) and no material unverified risks remain.

## Snapshot

| Field | Value |
|---|---|
| Repository | `CUBRID/cubrid-testcases-private` |
| PR | [#1741](https://github.com/CUBRID/cubrid-testcases-private/pull/1741) (`hornetmj`, `CBRD-26249-tc` → `develop`) |
| Comparison command | `git diff a4ca7e78e96644048b53e4b7a382dcd5dcc255d9 bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1` |
| Base SHA | `a4ca7e78e96644048b53e4b7a382dcd5dcc255d9` |
| Merge-base SHA | `a4ca7e78e96644048b53e4b7a382dcd5dcc255d9` |
| Head SHA | `bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1` |
| Changed files | `HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer` (`+1/-0`) |
| Snapshot time | `2026-12-29T21:28:31+09:00` |

## The change

```diff
diff --git a/HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer b/HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer
index 9231268ff..fc98878b5 100644
--- a/HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer
+++ b/HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer
@@ -19,6 +19,7 @@ Available administrator's utilities:
     copydb
     createdb
     deletedb
+    delvoldb
     diagdb
     installdb
     tranlist
```

## Confirmed findings

None (`P0`: 0, `P1`: 0, `P2`: 0, `P3`: 0).

## Testcase change checks

1. **Original failure preservation:** `HA/shell/_22_ha/bug_xdbms2525/cases/bug_xdbms2525.sh` is unmodified at `bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1`. It still executes `cubrid | grep -v version > cubrid.txt`, compares `cubrid.txt` against `cubrid.answer` via `compare_result_between_files`, and keeps every HA heartbeat, `cub_commdb` usage, failover notification, reload, and core-file check intact.
2. **Answer-file change justification:** Engine PR [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) (head `9e50c15c37774b423517805c5afa51c8737f2b49`) re-enables `{ADMIN, UTIL_OPTION_DELVOLDB, MASK_ADMIN}` in [`src/executables/util_service.c`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/src/executables/util_service.c#L171-L176) and adds `    delvoldb\n` right after `    deletedb\n` in [`msg/en_US.utf8/utils.msg`](https://github.com/CUBRID/cubrid/blob/9e50c15c37774b423517805c5afa51c8737f2b49/msg/en_US.utf8/utils.msg#L168-L174) message `23` (`MSGCAT_UTIL_GENERIC_CUBRID_USAGE`), which `util_service_usage()` prints on `stdout` (`src/executables/util_service.c#L745-L760`). Programmatic byte-for-byte comparison of rendered message `23` (filtered by `grep -v version`) against `cubrid.answer` at `bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1` passes with `EXACT MATCH: True` (53 lines, 4-space indentation, LF line endings).
3. **Unstable-move restoration:** N/A (not a quarantined test under `_25_unstable`).

## Safety facts and effects outside the diff

| Behavior / Consumer | Safety fact & evidence | Evidence level | Tested conditions & limits |
|---|---|---|---|
| `cubrid` CLI usage comparison in `bug_xdbms2525.sh` | `util_service_usage()` (`src/executables/util_service.c#L745-L760`) prints `msg/en_US.utf8/utils.msg` message `23`; `grep -v version` strips only line 1 (`cubrid utility, version %1$s`). Remaining 53 lines match `cubrid.answer` byte-for-byte (`EXACT MATCH: True`). | Level 4 (executed deterministic comparison against pinned `#8544` source and `bcf02c0640` blob) | Tested on `en_US.utf8` message catalog (the default test locale); 2-node HA runtime not executed locally. |
| Other `*.answer` files in `CUBRID/cubrid-testcases-private` | Inspected all matching `*.answer` paths (`HA/shell/_22_ha/bug_xdbms2525/cases/cub_commdb.answer`, `cubrid_heartbeat.answer`, `HA/shell/_12_bts_issue/bug_bts_9525_1/cases/usage.answer`, `HA/shell/_12_bts_issue/cbrd_24204/cases/usage[1-6].answer`, `shell_ext/HA/issue_10843/issue_10843_err/cases/usage.answer`): none assert the `cubrid` administrator utility list. Matches history of `#1649` (`005b02f3`), `#1483` (`e9bd08c9`), `#1429` (`ebd88835`), `#1247` (`81b2865c`). | Level 2 (pinned tree & commit history inspection) | Repository tree at `bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1`. |
| Merge timing relative to `CUBRID/cubrid#8544` | `CUBRID/cubrid-testcases-private` is outside `tc-pin.yml`, so PR #1741 must be merged manually together with (before or right after) `CUBRID/cubrid#8544` to avoid breaking HA shell `bug_xdbms2525`. | Level 2 (repository & PR metadata) | Operational coordination note, not a defect in PR #1741. |

## Coverage and verification

| Target / Domain | Owner | Invariant / Question | Evidence | Result | Remaining Action |
|---|---|---|---|---|---|
| `HA/shell/_22_ha/bug_xdbms2525/cases/cubrid.answer` | Coordinator (Testcase/Contract) | Answer-file change justification, line order, indentation (4 spaces), LF line endings, byte-for-byte match with `#8544` `cubrid` output | `git diff a4ca7e78e9..bcf02c0640`, byte-for-byte Python check against `#8544` (`9e50c15c37`) `msg/en_US.utf8/utils.msg` msg 23 | **PASS** (`EXACT MATCH: True`, 53 lines) | None |
| `HA/shell/_22_ha/bug_xdbms2525/cases/bug_xdbms2525.sh` (unchanged) | Coordinator (Testcase/Contract) | Original failure preservation (`cubrid \| grep -v version > cubrid.txt`, `compare_result_between_files`, HA heartbeat/failover/reload checks) | `git show bcf02c0640:HA/shell/_22_ha/bug_xdbms2525/cases/bug_xdbms2525.sh` | **PASS** (script untouched) | None |
| Other `*.answer` files in `CUBRID/cubrid-testcases-private` | Coordinator (Impact scan) | Whether any other answer file checks the `cubrid` utility list; consistency with historical utility-addition commits | `git ls-tree` `*.answer` scan; `git show --stat 005b02f3 e9bd08c9 ebd88835 81b2865c` | **PASS** (no other file lists `cubrid` utilities) | None |
| Systems / Concurrency / Storage & perf / Recovery / HA protocol | N/A | Engine C/C++ invariants | Diff touches only a single `.answer` text line (`+1/-0`); zero engine or HA code modified | **N/A** | None |
| `cubrid-static-check` | N/A | Static C/C++ checks | Not a `CUBRID/cubrid` C/C++ worktree | **N/A** | None |
| Shared challenge (dual model) | N/A | Second independent reviewer | Single-line `.answer` update deterministically verified byte-for-byte against `#8544` | **N/A** | None |

- **Checks run:**
  - Pinned diff (`git diff a4ca7e78e96644048b53e4b7a382dcd5dcc255d9 bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1`): exit 0, 1 file (`+1/-0`).
  - Deterministic Python comparison of rendered `msg/en_US.utf8/utils.msg` message `23` (`9e50c15c37774b423517805c5afa51c8737f2b49`, filtered by `grep -v version`) vs `cubrid.answer` (`bcf02c0640b93c1daaae60eb46b2f59ffbd7b8c1`): exit 0, `EXACT MATCH: True` (53 lines).
  - Repo-wide `*.answer` scan and utility-addition commit history check (`005b02f3`, `e9bd08c9`, `ebd88835`, `81b2865c`): exit 0.
- **Coverage limitation (non-blocking):** Live 2-node HA execution of `bug_xdbms2525.sh` was not performed locally (requires a 2-node HA cluster and a compiled `#8544` binary). Deterministic byte-for-byte comparison against `#8544` `msg/en_US.utf8/utils.msg` message `23` is sufficient for this single-line static usage answer update.

## Unverified risks and dropped candidates

None. No defect candidates were raised or dropped.

## Budget accounting

- **Budget mode:** Bounded default (`cubrid-code-review` single coordinator pass; no hard spending cap enforced by the harness; telemetry unavailable).
- **Agent count:** 1 (coordinator only; 5 engine specialist roles omitted as N/A for a 1-line `.answer` diff).
- **Target status:** Finite scope and single-pass verification completed cleanly without overshoot or follow-up rounds.
