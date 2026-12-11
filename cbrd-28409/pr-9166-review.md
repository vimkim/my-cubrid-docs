# Code Review Report — CUBRID/cubrid#9166 (CBRD-28409)

- **Review goal**: First full code review of [CUBRID/cubrid#9166](https://github.com/CUBRID/cubrid/pull/9166) (`[CBRD-28409] Check renamed files and PRs over 300 files in PR static checks`, author `mhoh3963`). The PR changes the composite action that feeds the file list to the `github-checks` static checks. The review was delegated by `vimkim` (`cubrid-review-intake` Step 4).
- **Most consequential result**: **No confirmed defects.** The new action lists exactly the non-removed files in the checked-out PR merge commit.
  - This includes files that were renamed, renamed across an extension, or type-changed, and PRs with more than 300 files.
  - It also stops listing paths that are missing from the checked-out tree, which removes a latent false failure in the old logic.
  - Only non-blocking `P3` notes remain. The most visible one is that the PR description still describes the superseded "paginated PR files API, up to 3000 files" design.
- **Verdict**: `no-confirmed-findings`. **Follow-up review required**: `no`.
- **Date**: 2026-12-11 (Asia/Seoul)

## Pinned snapshot

| Item | Value |
| --- | --- |
| Repository | `CUBRID/cubrid`, PR #9166, `develop` ← `mhoh3963:cbrd-28409` (fork PR) |
| Base (`develop` at snapshot) | `3cee9a656a82d84cfb64dc6479ae3a12cacde0df` |
| Merge base (review baseline) | `16bb2dccdc0c13f485111238d9e414f7b944a0ab` |
| Head | `10951bf26052052ccfe62ab6aea36f50814c094c` |
| Comparison | `git diff 16bb2dccdc0c13f485111238d9e414f7b944a0ab 10951bf26052052ccfe62ab6aea36f50814c094c` |
| Changed paths | 1: [`.github/actions/changed-files/action.yml`](https://github.com/CUBRID/cubrid/blob/10951bf26052052ccfe62ab6aea36f50814c094c/.github/actions/changed-files/action.yml) (+19/−9). No renames, deletions, submodules or binaries. |
| Linked TC PRs | `cubrid-testcases#4989`, `cubrid-testcases-private-ex#5736`: empty drafts (`changedFiles: 0`). No TC review is needed. |

The base and head were rechecked against the remote immediately before publication and were unchanged.

## What changed

**Before.** The action called the GitHub compare API `base.sha...head.sha` and kept only files with status `added` or `modified`. That had two consequences:

- A `git mv foo.c foo.cpp`, with or without edits, skipped the license, code-style, cppcheck and memory-wrapper checks.
- The compare API returns at most 300 files, so larger PRs silently lost files from every check.

**After** (final commit `10951bf260`):

```bash
sha='${{ github.sha }}'
if git fetch --no-tags --no-recurse-submodules --depth=2 origin "$sha" \
   && files=$(git -c core.quotePath=false diff --name-only --diff-filter=d "${sha}^1" "$sha"); then
  files=$(printf '%s' "$files" | tr '\n' ' ')
else
  echo "::warning::Could not list the changed files of ${sha}; the file checks are skipped."
  files=""
fi
```

On `pull_request`, `github.sha` is the PR merge commit that `actions/checkout` checks out. Its first parent is the base tip that GitHub merged into.

## Callers and effects outside the diff

The only caller is [`.github/workflows/check.yml`](https://github.com/CUBRID/cubrid/blob/10951bf26052052ccfe62ab6aea36f50814c094c/.github/workflows/check.yml):

- The trigger is `pull_request` only, to `develop`, `release/11.**` and `feature/**`.
- Four jobs consume `steps.files.outputs.added_modified`: `license`, `code-style`, `cppcheck` and `memory-monitor-check`.
- Each job uses `actions/checkout@v5` with defaults, so the checkout is depth 1 at `github.sha`, with credentials persisted.
- Each job runs the action with `continue-on-error: true`.

| Effect | Safety fact | Evidence | Result |
| --- | --- | --- | --- |
| The list is now taken from `merge^1..merge` instead of the compare API's `base...head` | On `pull_request`, `github.sha` is a two-parent merge commit whose tree is the checked-out tree. For a clean merge, a file differs from `merge^1` only if the PR side changed it. | Real run [48722634334](https://github.com/CUBRID/cubrid/actions/runs/48722634334): `HEAD is now at 4d333e4 Merge 10951bf2… into 3cee9a65…`. The reviewer compared real PRs #9114 (29 files) and #9147 (16 files): the action's list matched both `pulls/N/files` (non-removed) and the old compare filter exactly. | Cleared |
| The shallow checkout needs both parents | `git fetch --depth=2 origin <sha>` works by SHA on GitHub, which is the same mechanism `actions/checkout` uses. | Run 48722634334 log: `* branch 4d333e4… -> FETCH_HEAD`, then `changed files: .github/actions/changed-files/action.yml`, in the `code-style` and `memory-monitor-check` jobs. | Cleared |
| Renames, renames across extensions and type changes are now checked | `--diff-filter=d` keeps `A`/`M`/`R`/`C`/`T` entries under the new path. Correctness does not depend on rename detection: past `diff.renameLimit`, a rename becomes `A`+`D` and the new path is still kept. | Coordinator replay (below). The reviewer's 1,500-rename case listed all 1,500 new paths. | Cleared (intended) |
| No 300-file cap | Pure local `git diff`. The repository has about 2.5k tracked files, far below the step-output size limits. | Coordinator replay: 353 files listed. | Cleared |
| Removed files stay excluded | `--diff-filter=d` | Coordinator replay: `del.c` is absent. | Cleared |
| Base moved after the PR forked | `merge^1` is the base tip that was merged, so changes made only on the base are not listed. The old logic could list a path that no longer exists in the merge tree, for example when the base renamed it, and the `license` job then failed on `head: cannot open`. | Coordinator replay: `keep.c`, changed only on the base, is absent. Reviewer `out_s4_license_missing_file.txt`. | Cleared (improvement) |
| Fail-open when listing fails | Unchanged in design. The old code set `files=""` silently. The new code emits a `::warning::` annotation. | Reviewer `out_s2_failopen.txt` | Pre-existing design, slightly improved |
| Shell semantics under `bash -e -o pipefail` | Inside an `if` condition, `-e` is suspended, so a failing `$(git diff …)` takes the `else` branch. The output is a single line with no trailing space. An empty list gives `for f in ; do`, which is valid. | `shellcheck -s bash` clean; reviewer case 2a–2e | Cleared |

## Confirmed findings

None.

## Non-blocking notes (`P3`)

1. **N-1: stale PR description.** The body still says "list files with the paginated pull request files API (up to 3000 files)" and "warn when a PR changes more than 3000 files". The final commit replaced that design with the local merge-commit diff, which has no cap and no 3000-file warning.
   - The rationale for the final design (the file list always matches the checked-out tree on re-runs) is also missing.
   - Please update the body before the merge, because the squash commit message may carry it.
   - The superseded `65fe940e83` commit message has the same issue, but squashing makes it moot.
2. **N-2: renames of path-exempted legacy files are now checked.** Exemptions are keyed by path: `license_check_ignore_files.txt`, the `src/heaplayers/*` cppcheck skip, and the memory-check file exceptions.
   - A pure `git mv` of an exempted legacy file now fails the `license` job under its new name. The reviewer reproduced this by renaming `src/base/dtoa.c` to `dtoa_renamed.c` and running the extracted job body: `FAIL`, `exit=1`.
   - Likewise, `code-style` reformats a renamed legacy file.
   - This follows the PR's stated goal. A PR that moves such a file must update the exemption list in the same change. Consider mentioning this in the PR description.
3. **N-3: latent coupling to `pull_request` and a shallow checkout.** These cases are not reachable today, but matter if the action is reused.
   - The action assumes `github.sha` is a two-parent merge commit. Under `push` or `pull_request_target`, `${sha}^1..${sha}` silently lists only the last commit's or the base's files. The reviewer reproduced this in case 2c.
   - `--depth=2` re-shallows a full-history checkout (`fetch-depth: 0`), as in case 2d.
   - Optional hardening:
     - skip the fetch when `git cat-file -e "${sha}^1^{commit}"` already succeeds;
     - warn when `git rev-list --parents -n1 "$sha"` shows fewer than two parents;
     - or state the `pull_request`-only contract in the action `description`.
4. **N-4: naming and comments.** The output is still named `added_modified` although it now includes renamed and type-changed paths. The new comments contrast with "the PR files API", which never landed in the final code. Both are cosmetic.

**Pre-existing and not attributable to this PR:**

- `check.yml` inlines the space-separated list into the script text, so names with spaces split. The four such tracked paths, under `unit_tests/string_buffer/inp/`, have extensions that are not checked.
- `git` C-quotes names that contain `"` or `\`.

## Verification

| # | Check | Command / artifact | Result |
| --- | --- | --- | --- |
| 1 | Real GitHub Actions run of the new action on this PR's head | `gh run view 48722634334 --repo CUBRID/cubrid --log`: `github-checks`, event `pull_request`, head `10951bf2` | Pass. The depth-2 fetch by SHA succeeded. `changed files: .github/actions/changed-files/action.yml`. All four jobs passed. |
| 2 | Coordinator independent replay | Setup: a local bare origin with `uploadpack.allowAnySHA1InWant=true`.<br>The base has `keep.c ren.c pure.c del.c mod.c`.<br>The PR renames `ren.c`→`ren.cpp` with an edit, renames `pure.c`→`pure2.c` without one, deletes `del.c`, edits `mod.c`, and adds 350 `bulk/*.c` files.<br>The base then edits `keep.c`, and a `--no-ff` merge commit stands in for `refs/pull/N/merge`.<br>An `actions/checkout`-style depth-1 fetch is followed by the `run:` body taken verbatim from `action.yml` (git 2.47.3). | Pass. `exit=0`, `count=353` (350 bulk files + `mod.c pure2.c ren.cpp`). `del.c` and `keep.c` are absent. The history deepened to 3 commits. |
| 3 | Independent reviewer replay matrix (`sonnet`): renames, type change, symlink, mode-only, binary, submodule pointer, space and non-ASCII names, base rename after fork, cherry-picked change, 350 and 1,500 files, fail-open cases, `fetch-depth: 0`, non-merge `sha` | Scripts `build_repo.sh`, `run_action.sh`, `compare2.sh`; outputs `out_s1`–`out_s7` | Pass, except the latent `P3` cases N-2 and N-3 |
| 4 | Real-PR equivalence | `out_s7_real_compare.txt`: PRs #9114 and #9147, action list vs `pulls/N/files` vs old compare filter | Identical in both PRs |
| 5 | Static lint | `shellcheck -s bash` on the action body; YAML parse | Clean |
| — | `actionlint` on `check.yml` | Not run: the local shim had no version configured | Not run |

Not tested on a real runner:

- a re-run after GitHub has regenerated `refs/pull/N/merge` and the old merge SHA is unreachable. In that case `actions/checkout` fails first on the same fetch-by-SHA, so the action adds no new failure mode;
- fast-forwardable PRs. All three real PRs inspected had two-parent merge commits.

## Coverage

| Path / invariant | Owner | Evidence | Result |
| --- | --- | --- | --- |
| `.github/actions/changed-files/action.yml`, whole file | Coordinator + reviewer-ci | Diff read; checks 1–5 | No defect |
| Consumers in `check.yml` (`license`, `code-style` + `codestyle.sh`, `cppcheck`, `memory-monitor-check`) | reviewer-ci; coordinator read | Extracted job bodies run against new list kinds; `[ -d "$f" ]` skips submodule paths | No new defect; N-2 noted |
| Shared question: does the list match the checked-out tree for every relevant PR shape? | reviewer-ci (`sonnet`) and coordinator (`opus`), independently | Checks 2 and 3 | Both: yes |
| Engine roles (Systems, Concurrency, Storage, Recovery, HA) | — | Not applicable: only a GitHub Actions composite action changed, and no engine, WAL, buffer, HA or runtime code is affected | N/A |

**Dropped candidates (reviewer-ci, 7 raised):**

- D1 was downgraded from the reviewer's `P2` to `P3` N-1: it is a description inaccuracy, not a behavioral defect.
- D2, D3, D4 and D6 were kept as `P3` notes N-2, N-3 and N-4.
- D5 and D7 were classified as pre-existing.
- No candidate was disproven.

## Budget

- Mode: bounded; the user gave no absolute budget, and no hard cap was enforced.
- Agents: 1 reviewer subagent (`sonnet`, effort `xhigh`), with a target of about 25 minutes. It used about 7.9 minutes, about 110k tokens and 27 tool calls, so the target was met. There were no retries.
- The coordinator's own usage was not measured.
- Model diversity: the pstack `interrogate reviewers` pool is `opus, sonnet`. `opus` acted as coordinator and second seat, and `sonnet` as the independent reviewer.
