# Delta Code Review — CUBRID/cubrid#9166 at `58f3edba2d` (CBRD-28409)

- **Review goal**: Re-check PR [#9166](https://github.com/CUBRID/cubrid/pull/9166) after the author's follow-up commit, as the author asked in [this comment](https://github.com/CUBRID/cubrid/pull/9166#issuecomment-7611972759).
  - The commit addresses notes N-1 and N-3 of the [first review](pr-9166-review.md), which was taken at `10951bf260`.
  - N-2 is kept as intended behavior.
- **Most consequential result**: **No confirmed defects.** The new guard keeps the correct file list in the default shallow `pull_request` checkout. It no longer makes a full-history clone shallow. On a non-merge `github.sha`, it returns an empty list with an explicit warning instead of a silent partial list.
- **Verdict**: `no-confirmed-findings`. **Follow-up review required**: `no`.
- **Date**: 2026-12-11 (Asia/Seoul)

## Pinned snapshot

| Item | Value |
| --- | --- |
| Base (`develop` at snapshot) | `3cee9a656a82d84cfb64dc6479ae3a12cacde0df` |
| Merge base | `16bb2dccdc0c13f485111238d9e414f7b944a0ab` (unchanged) |
| Previous reviewed head | `10951bf26052052ccfe62ab6aea36f50814c094c` |
| New head | `58f3edba2d25863eb9362a82d52f6195d0e083eb` (single commit on top of `10951bf260`) |
| Delta | `git diff 10951bf26052052ccfe62ab6aea36f50814c094c 58f3edba2d25863eb9362a82d52f6195d0e083eb`: [`.github/actions/changed-files/action.yml`](https://github.com/CUBRID/cubrid/blob/58f3edba2d25863eb9362a82d52f6195d0e083eb/.github/actions/changed-files/action.yml) +15/−4 |

## What changed

```bash
if [ "$(git rev-parse --is-shallow-repository)" = "true" ] \
   && ! git cat-file -e "${sha}^2" 2>/dev/null \
   && ! git fetch --no-tags --no-recurse-submodules --depth=2 origin "$sha"; then
  echo "::warning::Could not fetch the parents of ${sha}; ..."
elif ! git cat-file -e "${sha}^2" 2>/dev/null; then
  echo "::warning::${sha} is not a pull request merge commit (... pull_request event only); ..."
elif files=$(git -c core.quotePath=false diff --name-only --diff-filter=d "${sha}^1" "$sha"); then
  files=$(printf '%s' "$files" | tr '\n' ' ')
else
  echo "::warning::Could not list the changed files of ${sha}; ..."; files=""
fi
```

The action `description` now states that it is for the `pull_request` event only.

The PR body was rewritten to describe the merge-commit diff and its rationale. That resolves N-1.

## Resolution of earlier notes

| Note | Status | Evidence |
| --- | --- | --- |
| N-1: stale PR description | **Resolved** | The current body describes `git diff --name-only --diff-filter=d <merge>^1 <merge>`, the shallow-only parent fetch, and the `pull_request`-only contract. It no longer mentions the API or the 3000-file limit. |
| N-2: path-keyed exemptions vs renames | Kept as intended (author's decision) | The author will update exemption lists in PRs that rename exempt files. |
| N-3: `pull_request`/shallow coupling | **Resolved** | Replay cases c, d (non-merge → empty list with warning) and b (full clone stays full) below. |
| N-4: output name and comments | Unchanged (cosmetic) | Not addressed. Non-blocking. |

## Safety facts for the new logic

- **Shallow detection is correct.** In a depth-1 checkout, the merge commit is a shallow boundary, so `${sha}^2` does not resolve and the fetch runs.
  - After `--depth=2`, both parents are present and the second `cat-file -e "${sha}^2"` succeeds.
  - Shown by case a and by the real CI run.
- **A full clone is never made shallow.** `--is-shallow-repository` is `false`, so the fetch is skipped. Shown by case b: `false 4` before and after.
- **An existing `fetch-depth: 2` checkout needs no fetch.** `^2` is already present (case e).
- **A non-merge `sha` gives an empty list with an explicit warning.**
  - This holds for both shallow and full checkouts (cases c and d).
  - In the shallow case, the action still performs a harmless depth-2 fetch first.
- **A fetch failure gives an empty list with a warning (case f).** This is the same fail-open design as before. The calling step keeps `continue-on-error: true`.
- **Shell semantics.**
  - Every command that can fail sits in an `if`/`elif` condition, so `bash -e -o pipefail` cannot abort the step.
  - `files` is initialized to empty before the branches.
  - `shellcheck -s bash` reports only SC2016 on the `'${{ github.sha }}'` template placeholder. That is a false positive: Actions substitutes the value before bash runs.
  - Git 2.15 or later is required for `rev-parse --is-shallow-repository`. Ubuntu 24.04 ships 2.43 or later.

## Verification

| # | Check | Command / artifact | Result |
| --- | --- | --- | --- |
| 1 | Real GitHub Actions run at the new head | `github-checks` run [48726724240](https://github.com/CUBRID/cubrid/actions/runs/48726724240), event `pull_request`, merge commit `4f1dd0e`, which merges `58f3edba` into `caee1bdb` | Pass. All four jobs printed `changed files: .github/actions/changed-files/action.yml`. No warning was emitted: the `::warning` strings in the log are only the echoed script source. |
| 2 | Coordinator replay, verbatim `run:` body of `58f3edba` | Same local origin as the first review: the merge commit stands in for `refs/pull/N/merge`, with renames, a delete, a base-only change and 350 bulk files. Git 2.47.3. Six checkout shapes were tested. | See below. All match the intended behavior. |

Replay output:

```text
[a-shallow-merge]    rc=0 before=true 1  after=true 3  count=353 nonbulk=[mod.c pure2.c ren.cpp] warn=[]
[b-full-merge]       rc=0 before=false 4 after=false 4 count=353 nonbulk=[mod.c pure2.c ren.cpp] warn=[]
[c-shallow-nonmerge] rc=0 before=true 1  after=true 2  count=0   warn=[... is not a pull request merge commit ...]
[d-full-nonmerge]    rc=0 before=false 2 after=false 2 count=0   warn=[... is not a pull request merge commit ...]
[e-depth2-merge]     rc=0 before=true 3  after=true 3  count=353 nonbulk=[mod.c pure2.c ren.cpp] warn=[]
[f-fetch-fail]       rc=0 before=true 1  after=true 1  count=0   warn=[Could not fetch the parents of ...]
```

The `before` and `after` columns give whether the repository is shallow and how many commits it holds.

## Coverage and budget

- **Coverage.** The coordinator reviewed the entire delta: one file, one hunk group. The unchanged callers in `check.yml` were re-examined against the new output. Only the warning paths are new, and the consumers already accept an empty list.
- **Unchanged since the first review.** Engine roles remain not applicable. N-4 and the pre-existing items, such as space-split names, are unchanged.
- **Budget.** Coordinator only; no new reviewer agent was launched for a 19-line delta. Bounded mode, with no hard cap enforced and usage not measured.
