# CBRD-28091 PR body revision 2 context

Resume metadata for the rev2 body update. This file is not uploaded.

## Source

| Field | Value |
| --- | --- |
| Ticket | [CBRD-28091](https://jira.cubrid.org/browse/CBRD-28091) |
| Source commit | `2c5225dbbef4b9ef29a73f2ab33aff5f59cef7f0` |
| Source branch | `vimkim:CBRD-28091` |
| Base | `develop` (merged `origin/develop` `08f8185500` in `2f822a38b0` on 2026-11-28) |
| Observed remote head | equals source commit (checked 2026-11-30) |

## Target

| Field | Value |
| --- | --- |
| Target repository | `CUBRID/cubrid` |
| Operation | `update` (body only) |
| Existing PR | [CUBRID/cubrid#8735](https://github.com/CUBRID/cubrid/pull/8735), open, ready for review |
| Existing title | `[CBRD-28091] Fix realloc failure check in catcls_get_db_collation` (unchanged) |
| Original body SHA-256 (decoded, no added newline) | `bc4cb5c1f1a7338f8a6d1349e0a66235f3b6120095cb09d959480d0e50a9b1fd` |

## Documents

| Role | Path |
| --- | --- |
| PR body | `cbrd-28091/pr-body-rev2.md` |
| Context | `cbrd-28091/pr-context-rev2.md` |
| Previous revision | `cbrd-28091/pr-body.md`, `cbrd-28091/pr-context.md` |

## Why revision 2

Greptile review thread `PRRT_kwDOAxqu7869ITa0` (P1) found that
`synccoll_check ()` frees `db_collations` in its error branch and again
at `exit`. Commit `2c5225dbbe` removes the error-branch free. The body
now lists the `util_sa.c` change and its verification.

## Verification evidence (2026-11-30, source `2c5225dbbe`)

- `debug_gcc` build and install: success.
- gdb fault injection, `cub_admin synccolldb -c synctest` on a fresh
  database (the old `testdb` is incompatible after the develop merge):
  `max_coll_cnt` 256 -> 2, realloc result forced to NULL.
  Output: `db_status=-3`, no free in the error branch, one free at
  `util_sa.c:3383` (`frees=1`), "Out of virtual memory: unable to
  allocate 304 memory bytes.", exit code 1.
- Without injection: `cubrid synccolldb -c synctest` reports that no
  synchronization is needed, exit 0.
- CI: `/run all` run 46358584783 in progress at drafting time.

## Proposed publication operations (require explicit confirmation)

1. Update the body of CUBRID/cubrid#8735 with `cbrd-28091/pr-body-rev2.md`
   after checking that the live body SHA-256 still equals the original
   value above. Title and ready status stay unchanged.
2. No source push.

## Publication record (2026-11-30)

- Confirmation: user replied "1. yes" to publishing rev2 on 2026-11-30.
- Prechecks: live body SHA-256 `bc4cb5c1f1a7338f8a6d1349e0a66235f3b6120095cb09d959480d0e50a9b1fd` equaled the baseline; checker (`--existing-body`) passed; source HEAD and PR head both `2c5225dbbef4b9ef29a73f2ab33aff5f59cef7f0`; PR open and ready.
- Operation: `gh pr edit 8735 --repo CUBRID/cubrid --body-file cbrd-28091/pr-body-rev2.md` (exit 0). Title, draft/ready state, and source branch unchanged.
- Verification: uploaded body SHA-256 `7e946350b934bfa1f0ad309ed2ab208a248e4710eee21684ab06884ee17f6776`, byte-identical to `pr-body-rev2.md`.
