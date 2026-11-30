# CBRD-27874 plan — VOT bound check before OOS access

Worktree: `/home/vimkim/gh/cb/CBRD-27874` (base `origin/develop` 7bfcaf7c8c). Tracker #1130 (parent #1129).

## Current code (develop, after PR #7990 and CBRD-28254)

- `heap_midxkey_get_oos_extra_size()` (`src/storage/heap_file.c`) calls
  `OR_VAR_IS_NULL (recdes->data, att->location)` before
  `heap_recdes_get_oos_inline_stub()`. The macro reads header + VOT[location], VOT[location+1]
  without checking `recdes->length`.
  - The CBRD-27874 comment's DDL path (ADD COLUMN -> latest-rep location) is already closed by
    CBRD-28254: `heap_midxkey_attr_extra_size()` maps through `heap_midxkey_locate_record_attr()`
    and returns the default length for missing attributes. Only the raw VOT read remains.
- `locator_fixup_oos_oids_in_recdes()` (`src/transaction/locator_sr.c`) reads
  `OR_GET_OFFSET_SIZE (recdes->data)` before any header check, then `OR_VAR_IS_NULL`, then a
  separate raw VOT read via a byte/short switch (int offsets hit `assert_release` + ER_FAILED).

## Change

1. `heap_midxkey_get_oos_extra_size()`: read the pair with `heap_recdes_get_var_offset_pair()`
   (validates header, offset size, and that both entries lie inside the record). On failure
   return 0 — the function's existing contract ("0 on error or not OOS"; corruption surfaces later
   when the value is read). NULL = equal flag-stripped offsets; non-OOS entry -> 0 without calling
   the stub helper.
2. `locator_fixup_oos_oids_in_recdes()`: replace `OR_GET_OFFSET_SIZE` + `OR_VAR_IS_NULL` + switch
   with `heap_recdes_get_var_offset_pair()`; on failure set `ER_HA_GENERIC_ERROR`
   ("malformed variable offset table while applying replicated heap record") and goto end —
   same error contract as the existing malformed-stub branch. Normal records: identical
   NULL / OOS decisions (flag-stripped offsets as in `OR_VAR_IS_NULL`).
3. Unit tests (ctest, `unit_tests/oos/test_oos_server.cpp`):
   - fixup rejects a record whose VOT is truncated (length cut inside the VOT) with
     ER_HA_GENERIC_ERROR and no write;
   - fixup rejects a record shorter than the header;
   - `heap_midxkey_get_oos_extra_size` via a `CUBRID_UNIT_TEST_ENABLED` bridge: truncated VOT
     -> 0, valid OOS record -> stub length, NULL var -> 0.

## Reviewer decisions (defaults taken)

- No new error code: replication reuses `ER_HA_GENERIC_ERROR` with a new message; size estimate
  keeps "return 0".
- `locator_fixup_oos_oids_in_recdes` now accepts 4-byte VOT offsets (the shared reader supports
  them) instead of `assert_release`+ER_FAILED. Records with OOS normally use short offsets.
- `int` key-size accumulation overflow (comment item) is left out of scope.
