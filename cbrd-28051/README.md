# CBRD-28051

Reject at DDL time a user table whose fixed-length part alone exceeds one page, and an `ADD COLUMN` that would leave
rows with STORAGE FORCE_INLINE values unable to fit.

- [pr-body.md](pr-body.md) — draft PR body (CUBRID/cubrid, base `develop`, head `vimkim:CBRD-28051`)
- [pr-context.md](pr-context.md) — draft context and publication record
