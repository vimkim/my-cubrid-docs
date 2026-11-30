<!-- Saved verbatim by the coordinator from the Claude Code in-process reviewer's final text (model: sonnet). -->

## Review report for PR #8838 (CBRD-27874): Concurrency, Recovery and HA

**No P0-P2 findings.** I found one P3 test and PR-text gap about the newly supported 4-byte VOT in the replica fixup. I did not build or run production code, so no claim reaches level 4 or 5.

### Pinned identity (verified)
- `git rev-parse HEAD` printed `43ad462780e7167754ea6423d7a667c81904727c`. `git status --short | wc -l` printed 0, so the checkout is clean.
- The merge-base with `7bfcaf7c8c` is `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`.
- `gh-pr-info` reported PR #8838 OPEN, `headRefName=CBRD-27874`, `baseRefName=develop`, and `headRefOid` equal to the head above.
- This is a review checkout, so I did not commit, push or post anything.

### Paths inspected
- `src/storage/heap_file.c`: the VOT helpers (11780-11910), `heap_midxkey_get_oos_extra_size` (12680), the key-sizing callers (16593, 16778), the writer (14231-14260, 14371-14520, 15240-15500), and `heap_recdes_get_oos_refs` and the bridge section (31086-31200).
- `src/transaction/locator_sr.c`: `xlocator_repl_force` (9163-9480), `locator_repl_prepare_force` (9008), `locator_copy_reused_oos_stub` and the fixup (16979-17185).
- `src/transaction/log_applier.c`: `la_flush_repl_items` and the `LA_IS_FLUSH_ERROR` handling (5740-5860, 7138, 9911, 9954).
- `src/transaction/locator_cl.c` (6950-7000), `src/communication/network_interface_sr.cpp` (1640-1760), `src/base/object_representation.h` (VOT macros) and `src/base/system_parameter.c` (6165-6205).
- `unit_tests/oos/test_oos_server.cpp` and the 4-byte-VOT fixtures in neighbouring OOS tests.

### Evidence-level scale
Levels are 1 (assertion only) to 5 (reproduced in the running database). Every safety fact below is level 2 or 3.

### Safety facts and invariants

**Invariant 1: HA replica apply**

- **Caller and error path (level 2).** The only production caller of `locator_fixup_oos_oids_in_recdes` is `xlocator_repl_force` (`locator_sr.c:9293`). A fixup error goes straight to `exit_on_error` (`:9297`, label at `:9461`), not to the per-row continue-on-error path. `exit_on_error` clears `thread_p->oos_oids`, aborts the row sysop and the outer topop, and returns the code. `network_interface_sr.cpp:1744` then calls `return_error_to_client`.
- **Applier reaction (level 2).** The applier turns any non-partial error into `ER_LC_FAILED_TO_FLUSH_REPL_ITEMS` (`log_applier.c:5865-5875`). `LA_IS_FLUSH_ERROR` then causes `la_shutdown()` and a return (`:7138`, `:9911`, `:9954`).
- **Consistency with neighbours (level 2).** The new error matches the sibling errors in the same function. "missing OOS OID" (`:17081`), "not enough OOS OIDs" (`:17122`), "malformed OOS inline stub field" (`:17135`) and "too many OOS OIDs" (`:17166`) all use `er_set(... ER_HA_GENERIC_ERROR ...)`. The `assert_release (error_code == ER_FAILED || error_code == er_errid ())` at `:9462` holds, because `er_set` leaves `er_errid() == ER_HA_GENERIC_ERROR`.
- **The old 4-byte path was worse (level 2).** The old switch hit `default: assert_release(false); error = ER_FAILED;` with no `er_set`. In a debug build that aborts the server. In release it records a notification-level `ER_FAILED_ASSERTION` and returns `ER_FAILED`. Either way the applier stalls, because the same record is retried forever. It failed for any 4-byte-VOT record that had a non-NULL variable column, since the switch ran before the OOS test. The new code removes that failure.
- **Accounting (level 3).** The loop order, the `oos_oid_count++` sites and the final `!= size()` check are unchanged. Only the VOT read is replaced. The new test `OR_GET_VAR_OFFSET (entry) == OR_GET_VAR_OFFSET (next_entry) || !OR_IS_OOS (entry)` is semantically identical to the old `OR_VAR_IS_NULL` (`object_representation.h:672-674`) followed by `OR_IS_OOS`. `heap_recdes_read_var_offsets` uses the same `OR_GET_BYTE/SHORT/INT` accessors as the old switch.
- **4-byte VOT with OOS columns is producible on the master (level 3).**
  - `heap_attrinfo_get_record_header_size` (`heap_file.c:14234-14258`) selects 4-byte offsets when `header_size + payload_size > OR_MAX_SHORT` (32767). The payload is measured after OOS demotion (`:14451`, `:14506`).
  - A fixed column such as `CHAR(40000)`, or a `STORAGE FORCE_INLINE` column (`csql_grammar.y:10745`), is never demoted. A `FORCE_OUTLINE` varchar in the same row then gives 4-byte offsets plus an OOS stub.
  - The writer sets the OOS flag on the entry for any offset size (`heap_file.c:15281-15300`), and `or_put_offset_internal` has an `OR_INT_SIZE` branch (`object_representation.h:2649-2660`).
  - Existing fixtures already treat 4-byte-OOS records as legitimate: `test_oos.cpp:63`, `test_oos_eager_diagnostics.cpp:116` and `test_oos_identity_stamp.cpp:112`.
- **Stub helpers handle 4-byte VOT (level 2).** `heap_recdes_get_oos_inline_stub` and `locator_copy_reused_oos_stub` go through `heap_recdes_read_var_offsets`, which has an `OR_INT_SIZE` case (`:11809-11816`). The applier's own raw-offset reader also handles it (`log_applier.c:3739-3751`).

**Invariant 2: representation**

- **Record layout (level 2).** The replicated record is the master's heap redo image. Its layout is the master's last representation, because `heap_attrinfo_transform_to_disk` always writes `last_classrepr`.
- **Relabelling (level 2).** The replica relabels the representation id with `or_replace_rep_id (recdes, last_repr_id)` (`locator_sr.c:9043`), and `la_disk_to_obj` is documented as "always use the current representation". The fixup iterates `attr_info.last_classrepr` with the same `location` indexing in the old and new code.
- **The old stub lookup of the previous row version.** This is untouched and is the only older-representation-aware step. `locator_copy_reused_oos_stub` finds the attribute by id in `old_recdes`'s own representation (`:17017-17030`).
- **New check versus old (level 3).** The new bound is `location > table_bytes/offset_size - 2`, where `table_bytes` is the whole record after the header, not the actual VOT size. A mis-sized layout is therefore still read in place from the record, exactly as the old code did.
  - The new code rejects such a record only once `location` runs past the record end.
  - My arithmetic model (probe below) puts that at 7, 13 or 27 entries beyond the VOT for 4-, 2- and 1-byte tables of a one-variable OOS record.
  - Before that point both versions read the same bytes. So the change is not worse than before, and not better either.

**Invariant 3: concurrency and recovery**

- **`recdes` is private (level 2).** In the replica path `recdes` points into the request's received copy area (`LC_REPL_RECDES_FOR_ONEOBJ`, `locator.h:68-75`, allocated at `network_interface_sr.cpp:1678`). `old_recdes` is a COPY into the scan cache (`locator_sr.c:9070-9085`). No page latch is held, so there is no shared state.
- **Concurrency verdict.** Both changed functions only read a caller-owned buffer, now with fewer bytes read and no new lock, latch or shared variable. Where `recdes` is a PEEK under a caller's page latch (for example `locator_sr.c:12438`), that latch covers the old and new reads identically. Concurrency is **not applicable** to this change.
- **Reachability (level 2).** The fixup has no caller outside `xlocator_repl_force` and the `CUBRID_UNIT_TEST_ENABLED` bridge (`:17178`). `heap_midxkey_get_oos_extra_size` is reached only via `heap_midxkey_attr_extra_size`, from `heap_attrinfo_generate_key` and `heap_attrvalue_get_key`. A grep of `vacuum.c`, `recovery.c`, `log_recovery*.c`, `log_manager.c` and `btree.c` for key generation, the fixup and `xlocator_repl_force` found no callers; the only hit was a comment at `log_manager.c:13224`. They are not reached from undo, redo or vacuum. Recovery is **not applicable**.
- **HA readers of a new NULL or default field.** There is no new record kind, field, log record or protocol change, so that check is **not applicable**.

### Commands run
- `git rev-parse HEAD`, `git status --short`, `git merge-base`, `gh-pr-info`, `gh pr view 8838 --json body,commits`. The body documents the 4-byte-VOT change under Implementation and claims 73 oos tests pass. I did not verify that claim.
- Many read-only greps and `sed` reads of the files above.
- Arithmetic probe (exit 0). It models the predicate copied from `heap_file.c:11790-11793`, not the production binary:
  - **Script:** `/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27874-pr-8838/08029e74-cbe2-4279-98e4-f5ddb56a2dbc/scratchpad/ev/bound_model.py`
  - **Output:** `.../scratchpad/ev/bound_model.out`, containing `checked 572400 false_rejects 0`.
  - **Coverage:** offset sizes 1/2/4, headers 8-40, 1 to 159 variable columns, record = header + aligned VOT + 0/24/100 bytes.
  - **Truncated lengths:** 10, 8 and 4 are all rejected.
  - **Not covered:** the model does not cover more than 159 variable columns, but the algebra holds for any count.
- A background run of an earlier, larger version of the probe was started and then stopped. Its output was discarded.
- I did not build. `build_preset_debug_gcc/` holds a partial build that someone else started: `build.log` stops at `[1267/1783]`, there is no `test_oos*` binary, and I left it alone.

### Shared challenge: can a well-formed or production-reachable record be handled worse after this change?

No such case found.

- **False error on a well-formed last-representation record: none.**
  - Algebra: the VOT has at least `n_var+1` entries, so `table_bytes/offset_size >= n_var+1`, and any `location <= n_var-1` passes the bound.
  - Probe: 0 false rejects in 572,400 cases.
  - Production flow: the fixup runs only for records flagged HAS_OOS, so inline-only rows never reach the new error.
- **Wrong OOS count: none.** Counting is unchanged. The one behavioural difference is that 4-byte-VOT rows now count correctly instead of failing.
- **Undersized midxkey buffer: none, and the midxkey function is logically equivalent to the old one.**
  - **Old flow:** an unbounded NULL test, then the bounded `heap_recdes_get_oos_inline_stub`, which uses the same pair read plus the OOS flag, and finally `decode`.
  - **New flow:** the bounded pair read, a NULL or non-OOS early return of 0, then the identical remainder.
  - **Result:** every input that returned a size before returns the same size now. Inputs that previously returned 0 still return 0. Only the stray out-of-bounds read is gone.
  - **Older-layout records:** `heap_midxkey_locate_record_attr` supplies `att->location` in the record's own representation (`heap_file.c:12651`), and both callers recache `read_classrepr` first (`:16568`, `:16770`). The older-representation case is unchanged.
- **Older-layout replicated records** (the replica's last representation has more variable attributes than the record's VOT): see Invariant 2. This is not a regression, and I found no realistic way to produce it, because DDL commits in log order.

### Candidate findings

**HA-1 (P3): the newly supported 4-byte-VOT replica fixup is untested and not called out in the PR text**
- **Location:** `locator_sr.c:17101-17107` (the removed switch), `unit_tests/oos/test_oos_server.cpp` (new tests).
- **Failure:** this is a gap, not a code defect. The change flips HA behaviour for rows with 4-byte VOT plus OOS columns, for example a row with `CHAR(40000)` plus an OOS varchar. Before the change the apply failed (debug abort, release stall). After it, the apply succeeds. No test covers the success path.
- **Test coverage:** `build_replicated_heap_recdes` hard-codes `OR_SHORT_SIZE` (`test_oos_server.cpp:140-152`), and both new tests use it. The truncation tests exercise only 2-byte tables.
- **PR description:** it says the 4-byte VOT is "also handled by the shared reader" but does not say that such rows previously failed the replica apply.
- **Fix direction:** add a fixup test with an `OR_OFFSET_SIZE_4BYTE` record. The builders in `test_oos_identity_stamp.cpp:101-120` already show how. Add one sentence to the PR body.
- **Evidence:** level 2-3. **Disproof attempt:** I checked whether anything else in the replica path rejects 4-byte rows and found nothing. **Replay status:** not replayed.

### Rejected hypotheses
- Wrong error propagation or code. Rejected: it matches the sibling errors, and the `assert_release` at `:9462` holds.
- Accounting drift in `oos_oids`. Rejected: the loop and increments are unchanged, and `exit_on_error` clears the vector.
- Latent race or latch change. Rejected: the buffer is private, and the new code reads less.
- Reachability from recovery, undo or vacuum. Rejected: no callers.
- New-error path leaks `attr_info`. Rejected: `goto end` runs `heap_attrinfo_end`.
- `OR_GET_SHORT` sign-extension changes the NULL or OOS decision. Rejected: `OR_MAX_SHORT` is 32767, so 2-byte offsets never go negative, and the old and new code use the same accessor anyway.

### Unresolved questions and observations (no P-rating)
- **Debug-build abort not demonstrated.** I did not demonstrate that the old 4-byte path aborts a debug server. The source shows `assert_release(false)` expanding to `assert(false)` under `NDEBUG`-off builds (`error_manager.h:189-195`). Cheapest check: run the base build with a 4-byte-VOT replicated row. That needs a built server, which I did not use.
- **Unit tests not run.** I did not run the new tests or confirm the PR's "73 pass". The cheapest check is `ctest -R oos` on this head, once the other session's build finishes.
- **Header reads before the fixup.** The header word is read before the fixup with no length check: `heap_recdes_contains_oos` at `locator_sr.c:9290`, and `or_replace_rep_id` at `:9043` (which uses `area_size`). So the new `length < 8` rejection is effectively reachable only through the unit-test bridge, not in production. This is an old, unrelated hardening point, reported separately.
- **Fixup errors abort the whole force area.** They bypass `locator_repl_add_error_to_copyarea` and the applier's ignore/retry list. That is the existing design for all fixup errors, not something this PR introduced.

### Coverage
**Complete** for the three assigned invariants and the shared question at source level, 25-minute budget respected. **Partial** on execution: there is no production-code run, and the arithmetic probe is a model.
