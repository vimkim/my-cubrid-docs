<!-- Saved verbatim by the coordinator from the Claude Code in-process reviewer's final text (model: opus). -->

I did not find a defect. For well-formed records the change behaves as before or better, in both callers. Coverage is complete against the five assigned invariants, except that I did not build or run the unit tests (the coordinator does that).

## Pinned identity (verified)
- `git rev-parse HEAD` = `43ad462780e7167754ea6423d7a667c81904727c`; merge-base with `7bfcaf7c8c` = `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`; the tree is clean.
- The patch sha256 is `fe9b3fe8d471b6fff0fe2b6083d88ef4d78c0edd3fd563db56f5b645c57f5742`, which matches the prefix you gave.
- diffstat: `heap_file.c` +23/-1, `locator_sr.c` +11/-25, `test_oos_server.cpp` +81.

## Paths inspected
- `src/storage/heap_file.c`:
  - 11779-11905: `heap_recdes_read_var_offsets`, `_get_var_offset_entry`, `_get_var_offset_pair`, `_get_oos_inline_stub`. These are unchanged and present in base.
  - 11617-11634: `heap_rec_layout_init`.
  - 11986-12010: `heap_attrvalue_point_variable`.
  - 12680-12747: midxkey extra size.
  - 14371ff, and the `heap_attrinfo_get_record_header_size` area: how the offset size is chosen.
  - 16173/16198 and 16370/16409: key_get / key_generate `or_init(buf_size)`.
  - 16574-16620 and 16762-16800: the two sizing call sites.
  - 31081-31085: `heap_recdes_has_valid_header`.
  - 31177-31224: the `CUBRID_UNIT_TEST_ENABLED` guard around the new bridge.
- `src/transaction/locator_sr.c` 17066-17170, the caller at 9285-9300, and `locator_copy_reused_oos_stub`.
- `src/base/object_representation.h`: lines 156-169, 505-672, and the offset-size and header macros.
- `object_representation_constants.h` 129-161; `src/object/object_representation.c`: lines 71 and 5797.
- `src/storage/heap_oos_value_ref.cpp` 48-104.
- `unit_tests/oos/test_oos_server.cpp` 107-195, 690-900.

## Invariants and safety facts

**1. Equivalence of the NULL/OOS decision (level 4 for the macro algebra, level 3 for the callers).**
- The old `OR_VAR_IS_NULL` computes `OVO(get(loc+1)) - OVO(get(loc)) == 0`. It reads through `OR_VAR_TABLE_ELEMENT_PTR` at `table + loc*os`, using `OR_GET_BYTE` (unsigned char), `OR_GET_SHORT` (signed short, sign-extended to int) or `OR_GET_INT`.
- The new `heap_recdes_read_var_offsets` (heap_file.c:11797-11820) reads the same addresses with the same macros, so signedness is identical. Equality of the masked values is the same as a zero difference. The new form also removes the old signed-subtraction overflow UB when 4-byte entries are garbage.
- The old locator flag read (OR_GET_BYTE/SHORT) and `OR_IS_OOS(offset)` match `OR_IS_OOS(entry)`.
- Probe: the real macros were extracted verbatim from the pinned header and compiled against an old-vs-new decision function. Cases: 1-byte exhaustive (65,536 pairs), 2-byte 65,536×9,363 pairs, and 4-byte 50M random pairs (one third share the offset and differ only in flags). Result: `cases=663679104 mismatches=0 exit=0`. The probe exercises the macro algebra only, not linked production code.
- midxkey: the new `!OR_IS_OOS → 0` early exit is equivalent to the old `heap_recdes_get_oos_inline_stub` returning ER_FAILED on `!OR_IS_OOS` (heap_file.c:11895-11898), which also gave 0.

**2. Bounds (level 3).**
- `has_valid_header` checks `length >= 8` before `OR_HEADER_SIZE`, which reads only bytes 0-3. `mvcc_header_size_lookup[8]` is indexed by `& 0x07`, so the maximum header is 32 and is then checked `<= length`.
- `read_var_offsets`: `table_bytes = length - header >= 0`, and it rejects when `location > table_bytes/os - 2`. That is exactly the condition `(location+2)*os > table_bytes`; I proved this algebraically for floor division with table_bytes ≥ 0.
- A huge location cannot overflow because the check is a comparison, not a multiplication. A negative location is rejected.
- `OR_GET_OFFSET_SIZE` can only return 1, 2 or 4 (flag 0 maps to 4), so the invalid-size branch is dead.
- MVCC insid/delid/prev-LSA flags only grow the header, and that growth is covered by the `header <= length` and `table_bytes` checks.

**3. No false rejection (level 3).**
- The new rejection set is exactly the set of inputs on which the old code read past `recdes->length`, whether through a header above the length or through entry `loc+1` past the end.
- A well-formed record holds a full VOT of `n_var+1` entries inside the record, and every variable attribute satisfies `location <= n_var-1`.
- midxkey uses `record_att` from `read_classrepr`, which matches the record's representation, so older-representation records are safe.
- The midxkey check is no stricter than the value-read path. `heap_attrvalue_point_variable` (heap_file.c:11997) applies the same `heap_recdes_read_var_offsets` bound, using the same `var_table` and `offset_size` that `heap_rec_layout_init` (11629-11630) derives. So any caller rejected here would already fail when reading the key value.
- The locator uses `last_classrepr` (pre-existing). If the representation ever mismatched, the new code errors only where the old code read out of bounds.

**4. midxkey sizing cannot become undersized (level 3).**
- For every input where the old code did not crash, `heap_midxkey_get_oos_extra_size` returns the same value as before. When the bounds fail, the old code fell through to `get_oos_inline_stub`, which applies the same pair bound and returned 0.
- Returning 0 on a malformed VOT matches what the value read does: it errors (`er_set ER_GENERIC_ERROR`, 11999-12003) before writing into the midxkey buffer.
- `or_init(&buf, midxkey->buf, buf_size)` bounds writes only in debug builds (16197, 16408). That is pre-existing and unaffected.

**5. Unit test validity (level 2-3, not executed by me).**
- `build_replicated_heap_recdes` (test 120-180) writes MVCC flags 0, so the header is 8 = `OR_MVCC_REP_SIZE + OR_CHN_SIZE`, with `OR_OFFSET_SIZE_2BYTE`. Both test assumptions are correct.
- Each truncated length exercises a different reject branch:
  - 10 bytes: entry 0 is inside and entry 1 is outside (the pair-bound branch).
  - 8 bytes: `table_bytes = 0`.
  - 4 bytes: `has_valid_header` fails.
- The well-formed midxkey case returns 1000: the placeholder OID is non-null and the length is 1000, so `decode_stub` takes the disk path and pending=NULL does not matter. `null_att` location 1 has equal offsets and returns 0.
- `ReplicaFixupRejectsTruncatedVariableOffsetTable` fails deterministically on the base code. The base bridge exists, but the string "malformed variable offset table" does not exist in base, so the message assertion fails without ASan.
- The bridge sits inside `#if defined(CUBRID_UNIT_TEST_ENABLED)` (heap_file.c:31177-31224). heap_file.c compiles as C++ (`cubrid/CMakeLists.txt:693`), so the C++-mangled declaration in the test links, as with the existing bridges.

## Shared challenge answer
No. I found no well-formed or production-reachable record that is handled worse after this change:
- **False error:** the rejection set equals the old out-of-bounds-read set.
- **Wrong OOS count:** the decisions are identical, as the probe and algebra show.
- **Undersized midxkey buffer:** midxkey returns exactly what it returned before.

One record class is handled better. A record with a 4-byte VOT and HAS_OOS used to hit `default: assert_release(false); error = ER_FAILED;` in the old locator fixup. That aborted debug builds, and in release it failed replication apply with no `er_set`. The new code handles it, and `heap_recdes_get_oos_inline_stub` and `locator_copy_reused_oos_stub` are size-generic. Such records are plausibly reachable: when header plus payload exceeds `OR_MAX_SHORT` (32767) after OOS demotion, for example with large non-demotable fixed columns, 4-byte offsets are chosen in `heap_attrinfo_get_record_header_size`.

## Candidate findings (none P0-P2)

**SYS-1 (P3): an undocumented, untested behavior change in replica fixup for 4-byte VOT records**
- **Location:** `src/transaction/locator_sr.c:17103-17118`, `locator_fixup_oos_oids_in_recdes`. The old hunk removed is the `switch (offset_size)` whose `default:` called `assert_release(false)` and set `ER_FAILED`.
- **Preconditions:** an HA slave applies a replicated insert or update whose row has `OR_OFFSET_SIZE_4BYTE` (or a 0 flag) and HAS_OOS.
- **What changed:** the base failed this case (abort in debug; in release, an error with no message). The head applies it correctly.
- **Problem:** the commit message says "NULL and OOS decisions for valid records are unchanged". That holds for the decision, but replica apply outcomes do change for 4-byte VOT records. No test covers 4-byte or 1-byte VOT on either path, because all tests build 2-byte tables.
- **Impact:** positive; this is a latent replication failure that the PR fixes without saying so.
- **Suggested fix:** state it in the PR or commit and add a 4-byte variant of `build_replicated_heap_recdes` that drives fixup to success.
- **Evidence:** level 2-3 (source only). I did not run a 4-byte fixup.

**SYS-2 (P3): the midxkey truncation assertions do not detect a regression without a sanitizer**
- **Location:** `unit_tests/oos/test_oos_server.cpp` around 889-898, `MidxkeyOosExtraSizeChecksVariableOffsetTableBounds`.
- **Problem:** on truncated input both the old and new logic return 0 with no error set. The old path read out of bounds and then `get_oos_inline_stub` rejected. The only observable difference is memory safety, and the repo's `CMakePresets.json` has no ASan preset, since `grep fsanitize=address` found nothing.
- **Test comment:** it says "the value read reports the corruption", but the test never reads the value.
- **What still guards the change:** the first test, through its error message, plus the well-formed equivalence checks.
- **Suggested fix:** use a guard page (an mmap'd page with the record placed at its end, and the next page set to PROT_NONE). Alternatively, document that the test relies on ASan, and drop or implement the value-read claim.
- **Evidence:** level 3.

## Rejected hypotheses
- **Sign extension of OR_GET_SHORT differs old vs new:** rejected. It is the same macro with the same int promotion (probe).
- **`OR_GET_OBJECT_VAR_TABLE`'s `short*` cast changes 1-byte or 4-byte addressing:** rejected. `OR_VAR_TABLE_ELEMENT_PTR` re-casts to `char*` or `int*`, so the address is `table + idx*os` either way.
- **Overflow in the `read_var_offsets` bound for a huge location:** rejected. The bound is a comparison, and the multiplication happens only after the check.
- **`has_valid_header` reads past a 4-byte record:** rejected. The length is checked before `OR_HEADER_SIZE`.
- **midxkey 0 return newly undersizes the buffer:** rejected. Old and new outputs are identical, and the value read rejects the same record.
- **The bridge leaks into production builds:** rejected. It is inside the `CUBRID_UNIT_TEST_ENABLED` guard.
- **The new locator error masks the oos_oids count checks:** not a regression. The rejection comes before `oos_oid_count`, just as the old NULL check did.

## Commands run
- `git rev-parse HEAD`, `git merge-base`, `git status --short`, `sha256sum` on the patch, `git diff --stat`. Outputs are as stated in the identity section.
- `git show 7bfcaf7c8c:src/storage/heap_file.c` and `:src/transaction/locator_sr.c` to compare the base functions.
- Macro-equivalence probe, `gcc -O2 -fwrapv probe.c && ./probe`. Output: `cases=663679104 mismatches=0`, `exit=0`. Files:
  - `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27874-pr-8838/08029e74-cbe2-4279-98e4-f5ddb56a2dbc/scratchpad/probe/probe.c`
  - `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27874-pr-8838/08029e74-cbe2-4279-98e4-f5ddb56a2dbc/scratchpad/probe/macros.h` (macros extracted verbatim from the pinned `object_representation.h`)
  - `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27874-pr-8838/08029e74-cbe2-4279-98e4-f5ddb56a2dbc/scratchpad/probe/probe-out.txt`
- Various `grep`/`sed` reads of the paths listed above.

## Unresolved questions
- I have not run the two new tests. The coordinator's `ctest -R oos` needs to confirm that the 1000/0 well-formed expectations pass and that the error message matches.
- No end-to-end execution evidence yet shows that a 4-byte VOT plus HAS_OOS record is producible through SQL and now replicates correctly. The cheapest check is a unit test with a 4-byte `build_replicated_heap_recdes` variant.

## Coverage
Complete for invariants 1-5 and the shared question. Execution is limited to the macro probe; I did no build or test run.
