# PR Context: CBRD-28312

- Ticket: [CBRD-28312](https://jira.cubrid.org/browse/CBRD-28312)
- Operation: `create` (Draft PR)
- Created PR: [#9033](https://github.com/CUBRID/cubrid/pull/9033) (Draft)
- Source repository: `github.com/vimkim/cubrid` (remote `vk`)
- Source branch: `CBRD-28312`
- `SOURCE_COMMIT`: `2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`
- Observed remote head (`vk/CBRD-28312`): absent prior to initial push
- Target repository: `CUBRID/cubrid`
- Target base: `develop` (baseline `e228a2a9d0342c4c0c04950932300f467a1d3a5c`)
- Proposed title: `[CBRD-28312] Reuse per-thread scratch and inline storage on server DML`
- Docs task branch: `cbrd-28312-pr-docs` (integration target: `main`)
- Repo-relative doc paths:
  - `cbrd-28312/pr-body.md`
  - `cbrd-28312/pr-context.md`
  - `cbrd-28312/after-benchmark.md`
  - `cbrd-28312/README.md`
- Public benchmark report URL: `https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-28312/after-benchmark.md`
- Authorization record: Standing user authorization in Herdr Commander kickoff (`2026-12-08`): "investigate/profile, implement, verify correctness and before/after performance locally, push branch to vk, open Draft PR to CUBRID/cubrid:develop, and run cubrid-pr-flow start --pr <N> --ticket CBRD-28312 --json", default `--assignee vimkim`, keep PR in Draft, never merge PRs or mutate JIRA or resolve review threads.

## Static Analysis Summary (`origin/develop` `e228a2a9d0`..`2a3afdeaf9`)

| Check | New | Dispositions |
| --- | --- | --- |
| `cppcheck` (high-signal) | `0` | Clean |
| `clang-tidy` (`bugprone-*`) | `0` (base side incomplete on compile env) | 0 head findings in `heap_oos.cpp`, `heap_pending_record.cpp`, `oos_util.cpp`, `thread_entry.cpp`, `thread_entry_task.cpp`; remaining findings in large legacy files are pre-existing |
| PMD CPD (`100+` tokens) | `0` | Clean |
| Lizard function complexity | `3` flagged | `heap_attrinfo_transform_to_disk_internal` (+8 CCN), `heap_recdes_get_oos_refs_impl` (new template wrapper CCN 15), `heap_attrinfo_serialize_oos_value` (+7 CCN); all linear staging/wrapper logic |

## Publication Operations Executed

- Pushed `CBRD-28312` (`2a3afdeaf918412d3dfae67b2cdb214da55b6b0f`) to `vk`.
- Created Draft PR [#9033](https://github.com/CUBRID/cubrid/pull/9033) targeting `CUBRID/cubrid:develop` (`--assignee vimkim`).
- Handing off to `cubrid-pr-flow start --pr 9033 --ticket CBRD-28312 --json`.
