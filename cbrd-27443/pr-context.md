# PR Context — CUBRID/cubrid#8094 (CBRD-27443)

- Ticket: `CBRD-27443`
- Target repository: `CUBRID/cubrid`
- Operation: `update` (`https://github.com/CUBRID/cubrid/pull/8094`)
- Existing title (preserved): `[CBRD-27443] Fix inherited descriptors in background service lifecycles`
- Existing PR state: `OPEN`, `isDraft: true` (preserve Draft)
- Source repository / branch: `vimkim/cubrid` (`vk`) / `CBRD-27443-fd-clean`
- Target base branch: `develop` (`merge_base`: `ee53a5045e4403395d4519684768dab6fc8c9447`)
- Prior remote head commit: `519f8dc7349f33fdb87867e693b6bd03cdc78502`
- `SOURCE_COMMIT`: `49ab68129697f9d7872879ffa1044f8709d88ed6`
- Original GitHub PR body SHA-256 (UTF-8, pre-update): `6cb4aac7c31b85621f5272fc7bfbb5f29d1c6c7a58f8ddfcf8bc48912924e1bf`
- Docs branch / integration branch: `docs/cbrd-27443-pr-49ab681` -> `main`
- Body file (repo-relative): `cbrd-27443/pr-body.md`
- Context file (repo-relative): `cbrd-27443/pr-context.md`
- Linked public explanation URL: `https://github.com/vimkim/my-cubrid-docs/blob/main/cbrd-27443/CBRD-27443-background-fd-lifecycle_0809a48_codex.md`

## Static Check Disposition (`ee53a5045e..49ab681296`)

| Check | New | Disposition |
| --- | --- | --- |
| `cppcheck` | 0 | Pass |
| `clang-tidy` | 0 | Pass |
| `PMD CPD` | 0 | Pass |
| `lizard` complexity | 10 | Reviewed (`hb_resource_job_confirm_start` CCN improved `20 -> 15`) |
