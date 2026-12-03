# Repository guidance

This repository holds lasting CUBRID analysis and PR documentation.

Before CUBRID-related work, read `/home/vimkim/my-cubrid/CUBRID.md`.
Its personal policies override repository-local guidance.

## What belongs in Git

- Keep substantive analysis, research, accepted designs, review guides,
  CI/failure reports, and PR bodies or review replies prepared for use.
- Keep scratch notes, intermediate drafts, transcripts, raw downloads,
  logs, generated inventories, and caches in ignored local paths.
  Summarize useful evidence in durable documents; promote selected documents
  out of scratch paths before committing.
- Retain supporting files only when needed to read, render, or substantiate
  a selected document. Justify each retained supporting path.
  Repository guidance and ignore configuration also qualify.

## Where documents belong

- Search ticket directories and `code-analysis/` before writing.
  Read relevant reports and their revision limits; extend an existing
  report when its scope matches.
- Put ticket-specific documents in top-level `CBRD-XXXXX/` directories.
  Reuse existing directories and spelling, including lowercase names.
  Identify related PRs in the directory's `README.md`.
- Put shared subsystem, architecture, build, and performance analyses in
  `code-analysis/<topic>/`. Reuse short, stable topic names.
  Keep ticket decisions with the ticket and link shared explanations.
- Use short descriptive filenames for new reports, such as `ci-analysis.md`
  or `review-guide.md`, and one Markdown file per report. Record relevant
  revisions and dates in the report or companion context. Use the README
  index for navigation; do not require SHA or author suffixes in new names.
- Extend an existing report when its scope matches. Preserve separately cited
  historical snapshots and reviewed drafts. Add a short purpose or PR
  discriminator only when distinct reports would otherwise share a path.
  Preserve existing paths, including established revision and author suffixes.

## Required procedures

Read the relevant section of `DOCUMENTATION.md` before the named action:

- **Create or substantively revise an analysis:** follow
  [Analysis writing](DOCUMENTATION.md#analysis-writing) for scope,
  source revisions, evidence, technical explanation, and experiments.
- **Move existing analyses:** follow
  [Analysis moves](DOCUMENTATION.md#analysis-moves) to preserve historical
  findings, experiment records, links, and rendering assets.
- **Create, modify, move, or remove an important Markdown document:**
  update its ticket or topic README in the same change, following
  [README index](DOCUMENTATION.md#readme-index).
  Create a missing index; keep `code-analysis/README.md` navigable.
- **Commit, hand back a branch, or merge locally:** follow
  [Commit and local merge checks](DOCUMENTATION.md#commit-and-local-merge-checks).
  Audit the entire incoming history, including other agents' changes.
  Preserve valuable local material before cleanup.

These procedures supplement the inherited Git workflow.

## Parallel publication

This repository is Tier 1. Several agents, such as parallel Herdr Spaces that
publish review reports, write to it at the same time.

- Write, stage, and commit only in your own sibling task worktree based on
  `main`. Never edit in the primary `main` checkout. If it has tracked
  changes, preserve them and report them.
- After the checks below, land the branch from the task worktree with
  `git-tier1-land`. It serializes concurrent landings under a lock, rebases
  onto the current remote `main`, pushes without force, and fast-forwards
  `main`. If it is blocked, report the reason. Do not merge or push by hand.
- Pushing here needs no approval. Posting a link to a pushed document on
  GitHub, JIRA, or chat follows the calling workflow's approval rules.

## Agent skills

### Issue tracker

Use local Markdown under `.scratch/`. Before working with specs, tickets,
or maps, read `docs/agents/issue-tracker.md`.

### Triage labels

Use the default five triage roles. Before assigning a role, read
`docs/agents/triage-labels.md`.

### Domain docs

Use a single-context layout. Before exploring domain concepts or recording
decisions, read `docs/agents/domain.md`.
