# Third delta TC review — CUBRID/cubrid-testcases-private-ex#4918 (`[CBRD-26249]`) at `624c9c476c`

- **Review date (`Asia/Seoul`):** 2026-12-29
- **Engine PR:** [CUBRID/cubrid#8544](https://github.com/CUBRID/cubrid/pull/8544) at `9e50c15c37`, reviewed in [pr8544-delta7-review.md](pr8544-delta7-review.md)
- **Earlier report:** [tc-4918-delta2-review.md](tc-4918-delta2-review.md) (`43803d24e4`, GitHub `APPROVE`)
- **Verdict:** **`no-confirmed-findings`**. `Follow-up review required: no`. GitHub review: `APPROVE`.

**Main result.** The new section 9 covers defect `F5` of the engine review in both reported orders, and all 64 checks pass on a debug build of the engine head. No earlier check was removed or weakened since the last approval.

## Snapshot

| Field | Value |
|---|---|
| Comparison | `git diff 8ff187c297cd516dd1461b729ab441bbfea8cdec 624c9c476c61b5ca6da8e225c525c53c565f1b56` (2 files, `+354/-0`, sha256 `1d2391f4913bfd96a54fb32aee9de5ea461c15b3333dac32525054493cb29ddf`) |
| Base = merge base | `8ff187c297cd516dd1461b729ab441bbfea8cdec` |
| Head | `624c9c476c61b5ca6da8e225c525c53c565f1b56` (checked again before publishing) |
| Change since `43803d24e4` | `cbrd_26249.sh` moved to `shell/_40_guava/` with 41 added lines and none removed. The answer file is unchanged. |

## The change

Section 9 takes a level 0 backup, makes `addvoldb` fail after the volume is formatted, deletes the last volume and runs `restoredb`. It does this once with nothing after the deletion and once with a new volume that takes the deleted id.

- The failure is real and needs no debug build: a non-empty directory stands in the place of `_vinf`. The check requires the error to name `_vinf`, so an earlier failure does not count.
- The re-added volume is larger than the undone one. Volumes round up to 64 MB, so 100M becomes 128 MB and 20M becomes 64 MB. The size check therefore tells the two files apart.
- The engine before the fix aborted on the first of these orders in the [previous engine review](pr8544-delta6-review.md). This review did not run the testcase on that build.

The move is right: the issue is an Improve planned for `guava`, and the shell rules place such a TC in `_40_guava`. The extra line in the answer of `bug_bts_15912` lists the new `delvoldb` utility, which is the intended engine change.

## Checks run

| Check | Result |
|---|---|
| `cbrd_26249.sh` on engine `9e50c15c37`, debug | 64 OK, 0 NOK. Run as eight independent parts in parallel with a small stand-in for CTP `init.sh`; sections 1 and 2 share a database and ran together. |
| `cubrid-tc-rules-check` | PASS: 0 errors, 8 warnings, all about the subjects of commits already pushed |
| CI | The shell suite passed in [run 52368245248](https://github.com/CUBRID/cubrid/actions/runs/52368245248) at the engine head. The per-test result was not available in the local index. |

Section 9 does not cover a volume that redo mounts but never caches. That state needs a kill between two log records; the engine review checked it with gdb.

## Findings

None.

## Merge note

Keep this PR open until the engine PR merges. If resolving the engine's `develop` conflict changes a message this testcase matches, update it with that head.
