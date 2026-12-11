# Reviewer report — engine (Systems + HA/compat + shared alignment question)

Model: opus (Claude Code in-process subagent). Saved verbatim by the coordinator from the agent's final text.
Usage reported by harness: 117951 subagent tokens, 35 tool uses, 382835 ms.

---

I found no defect introduced by this PR. One low-priority defect in the shared helper `repl_key_unpack_log` is older than this PR, and it makes one claim in the PR description only partly true. I proved everything by reading source, without running anything: I did not build, so no probe was run.

## Pinned identity
- Checkout: `/home/vimkim/gh/cb/CBRD-28496`. `git rev-parse HEAD` printed `5897202a99cb747c0396562c57eb3431c3aa41f0`, which is the head. The tree was clean.
- Base and merge-base: `7ccb5bc867707a637f8bd82ea8dbf30522b3466f`. `git diff --stat` showed one file changed, `src/transaction/log_manager.c`, +11/−4, and the diff matches the brief.
- Testcase repo (read only): `/home/vimkim/gh/cb/CBRD-28496-pr-5492` at `b3035a7040`.

## Paths inspected
- `src/transaction/log_manager.c`: 6469–6490 (`log_repl_data_dump`), 6524–6595 (`log_dump_data`), 6963–7016 (`log_dump_record_replication`), 7383–7385 (dispatch), 7478–7546 (page buffer in `xlog_dump`), 4860–4920 (`log_append_repl_info`)
- `src/base/replication_key.c` (`repl_key_unpack_log` and its readers) and `src/base/replication_key.h`
- `src/transaction/replication.c`: 60–100 (`repl_data_insert_log_dump`), 361–390, 409–700 (the writer), 731/762 (the two `_db_serial` writers), 1063–1103 (`repl_debug_info`). Also the writer before #7374: `git show fcf619e9b6^:src/transaction/replication.c`, lines 360–455.
- `src/transaction/locator_sr.c`: 10635–10670, 11470–11510, 17130–17142 (OOS replication items)
- `src/query/serial.c`: 1758 and 1762
- `src/transaction/log_applier.c`: 3440–3500
- `src/transaction/log_append.cpp`: 1251 and following, 1312 (`prior_lsa_gen_record`, which never compresses)
- `src/transaction/log_reader.hpp`: 315–350; `src/transaction/log_storage.hpp`: 62–86; `src/transaction/log_page_buffer.c`: 2186, 2277, 2310 (in-place decryption)
- `src/object/object_representation.c`: 1171, 2039, 2184, 2568–2611, 5067–5230, 5584; `src/base/object_representation.h`: 54 and 1678–1697; `src/base/memory_alloc.h`: 68–77
- `cubrid/`, `sa/` and `cs/` `CMakeLists.txt`; `win/`; `src/executables/util_sa.c:1971`

## Invariants and safety facts

**1. Every record routed to `log_repl_data_dump` has the layout that `repl_key_unpack_log` parses (level 3).**
- All `LOG_REPLICATION_DATA` payloads come from one writer, `repl_log_insert_internal`. The only place that sets `repl_type` is `replication.c:457`; the other at `:818` is for statements only.
- That writer's callers are `locator_sr.c:10649`, `:10663` and `:11484` (row and OOS items), `:11502` (update), and `serial.c:1758` and `:1762` (`_db_serial` issue and write-back).
- The writer always packs: key length (4 bytes), then the class name via `or_pack_string_with_length`, then `or_pack_mem_value` (padded to 8 first), then the metadata length (4 bytes), then the 8-byte digest. A serial write-back adds 4-byte padding, a magic value, a length and a value; a serial issue adds a magic value and 0.
- The writer trims the length to the bytes written (`repl_rec->length = CAST_BUFLEN (ptr - repl_rec->repl_data)`).
- The reader does not require the digest to end the record (`*metadata_length > r.remaining`). So the serial tails are accepted.
- `RVREPL_DATA_UPDATE_START` and `RVREPL_DATA_UPDATE_END` come from the same function: only the rcvindex is renamed (replication.c ~460–475), so the layout is the same.
- `RVREPL_OOS_INSERT`, `RVREPL_DUMMY_OOS_RECORD` and `RVREPL_OOS_REUSE` use the same `repl_log_insert` call with the row's key and RK index (locator_sr.c 10649 and 11484). So the layout is the same.
- None of the 8 rcvindexes routed at log_manager.c 6979–7010 has a different layout.
- One exception exists. When `datayn` is false, locator_sr.c:10664 can write a `LOG_REPLICATION_STATEMENT` record with rcvindex `RVREPL_DATA_INSERT` or `RVREPL_DATA_DELETE` and length 0 (the writer sets `repl_data=NULL, length=0`). This record also reaches `log_repl_data_dump`. The old code read past the record into whatever bytes follow it. The new code returns false because `length <= 0` and prints "Invalid replication data log". This is an improvement.

**2. Shared challenge: the padding is computed from the start of `data`, but `or_get_align64` aligns the absolute address. The two agree because `data` is always 8-byte aligned (level 3).**
- In-page path: `xlog_dump` uses `aligned_log_pgbuf = PTR_ALIGN (log_pgbuf, MAX_ALIGNMENT)` (log_manager.c:7490, 7546). `LOG_HDRPAGE` is 8+2+2+4 = 16 bytes, so `area` sits at +16. `LOG_READ_ADD_ALIGN` aligns the offset to `DOUBLE_ALIGNMENT` (8), and a page change resets the offset to 0 (log_reader.hpp:315–335). So `area + offset` is 0 mod 8.
- Path for records that span pages: `malloc (length)`, which returns at least 8-byte alignment.
- Compression cannot occur. `prior_lsa_gen_record` never compresses replication records, and `log->length = repl_rec->length` is a plain value. So `ZIP_CHECK` is false and the NULL `log_dump_ptr` is never used. A corrupted length with the top bit set would call `log_unzip(NULL, ...)`, but that risk existed before this PR.
- TDE: pages are decrypted in place into the same aligned buffer (log_page_buffer.c:2186, 2277, 2310). Alignment does not change.
- The writer packs into a `malloc` buffer, so for it too the position inside the buffer and the absolute address agree mod 8. The key's inner alignment (between the domain and the value) is fixed when the key is packed. Each later copy starts 8-aligned: the log append, the reader's `malloc`, and the applier's `malloc` of `packed_key_value`. So the inner padding stays valid.
- The 4-byte padding after the key also agrees. The writer pads `(ptr - start) & 3` from a start that is 4-byte aligned in absolute terms (object_representation.c ~5140). The reader pads from the start of `data` (replication_key.c ~339), and `data` is 8-aligned.
- Both cases of padding before the key are covered by the author's test, which I did not replay. In `dba.t` the key starts at offset 16, so no padding is needed. In `dba.tbl_with_a_longer_name` the name pads to 28 bytes, so the key is at 36 and needs 4 bytes of padding. That is level 4 only as the author reports it.

**3. Systems.**
- **Linking (level 2):** `replication_key.c` is built into the server (`cubrid/CMakeLists.txt:338`) and SA (`sa/CMakeLists.txt:365`), and also CS (`cs/CMakeLists.txt:314`). `log_manager.c` is built only into the server (`:483`) and SA (`:483`). So every binary that contains `log_manager.c` also has the helper. `diagdb` calls `xlog_dump` inside `libcubridsa` (util_sa.c:1971), so no Windows export entry is needed. `win/` contains only `.def` files.
- **Header:** `replication_key.h` forward-declares `struct tp_domain`, the same tag that `replication.c` and `log_applier.c` already include. I expect no conflict and no warnings. The three output variables are output arguments, so the compiler will not report them as unused.
- **Const cast:** `(char *) key_bytes` passes the pointer to a function that only reads it. `replication.c:85` does the same.
- **Ignored return of `or_unpack_mem_value`:** the old code ignored it too. `db_make_null (value)` runs before any early return, so a failed unpack prints NULL, and `pr_clear_value` is safe.
- **Early return when parsing fails:** `value` is not touched on that path, and no cleanup is needed.
- **Output format:** `C[%s] K[%s]` is unchanged. The testcase repo has no parser of `C[`/`K[` other than the new cbrd_28496 testcase. I grepped the `.sh`, `.exp` and `.answer` files under `shell/`.

**4. HA: not affected (level 2).**
- `log_repl_data_dump` is static. All 8 references are inside `log_dump_record_replication`. The call chain is `log_dump_record` (7385) ← `xlog_dump` (7680) ← `util_sa.c:1971`, which is `diagdb` in SA mode only.
- The server's write path, log shipping, and applylogdb (`log_applier.c:3460`) are unchanged. No log or protocol format changed.
- `repl_debug_info` (replication.c:1063–1103) still reads the class name from byte 0, which is wrong. It is under `#if defined(CUBRID_DEBUG)`. A grep of CMake files, headers and project files found no definition of `CUBRID_DEBUG`, and the function has no callers. It is dead code, so it does not matter. It is defective code that existed before this PR.

**5. Consistency with the other readers.**
- The new code matches `repl_data_insert_log_dump` (replication.c:79–89) almost exactly: same helper, same cast, `or_unpack_mem_value` on `key_bytes`.
- The applier calls the same helper and copies `key_bytes` into an 8-aligned `malloc` buffer.
- The dumper ignores the digest and the serial tail. That keeps the format unchanged on purpose.

## Candidate findings

**SH-1 (P3, older than this PR, not introduced by it).** `repl_key_unpack_log` does not do what its comment and the PR description say for records written before the RK digest. Most of those records are rejected.
- **Location:** `src/base/replication_key.c`, `repl_key_unpack_log`, the branch `if (r.remaining == 0) { /* a row log written before the RK digest was logged ends here */ ... }`. The new dumper hunk in log_manager.c:6475–6481 inherits the behaviour.
- **Preconditions:** a `LOG_REPLICATION_DATA` record written by a build older than fcf619e9b6 (#7374, CBRD-26246, which is an ancestor of the base). The new dumper (`diagdb -d 8`) or applylogdb reads it.
- **Source argument:**
  - The writer before #7374 (`git show fcf619e9b6^:src/transaction/replication.c` lines 398–455) sizes the buffer as `OR_INT_SIZE + or_packed_string_length + OR_VALUE_ALIGNED_SIZE(key)` and never trims `repl_rec->length`. The trimming line `CAST_BUFLEN (ptr - repl_rec->repl_data)` first appears in fcf619e9b6 (`git log -S`). The log stores `log->length = repl_rec->length` (log_manager.c ~4905). So unused bytes from the size estimate follow the key.
  - `OR_VALUE_ALIGNED_SIZE` is `or_db_value_size + MAX_ALIGNMENT`. For a built-in INT key, the estimate is domain 4 + value 4 = 8, so 16 bytes are reserved. The bytes written are the padding before the key (0 or 4) + 12. The unused tail is therefore `4 − padding`.
  - The padding before the key is 4 only when the class name padded to 4 bytes is ≡ 4 mod 8, which means a name length of 0–3, 8–11 or 16–19. For other names (for example `dba.t` or `dba.cp__p__p1`) at least 4 bytes are left over.
  - With those bytes left over, the reader reads a metadata length of 0 (zero-filled in the `memset` era, otherwise garbage). That value is not 8, so the function returns false.
- **Effect on this PR:** the dumper prints "Invalid replication data log" for many records written before #7374, not the class and key. The PR description claims "RK digest 없는 옛 로그도 받음" (old logs without the digest are also accepted), which is only partly true.
- **Not a regression:** the base dumper printed a wrong or empty class name for every record of every format.
- **Applier side (older than this PR):** a master log written before #7374 fails with the generic "Invalid replication-key metadata in data log." instead of the intended "Upgrade the master first" message (log_applier.c ~3460–3472).
- **Impact:** low and diagnostic only. Old 10.2–11.4 release logs normally cannot be opened directly by a develop build, so the scope is mostly databases created by develop builds before #7374 (Dec 2026).
- **Fix direction:** soften the claim in the PR description and in the helper's comment. Alternatively, accept zero-filled tail bytes of up to `MAX_ALIGNMENT` as "no digest", but records from before the `memset` was added have garbage there. The PR should not need code changes for this.
- **Evidence:** level 3 (arithmetic on the source). Unproven by execution.
- **Cheapest decisive check:** call `repl_key_unpack_log` on a buffer laid out like the old writer's (class `dba.t`, an INT key, a length that includes the unused tail), in a unit test linked against `libcubridsa`. Or run `diagdb -d 8` on a log produced by a build older than #7374. Not replayed.
- **Attempts to disprove it:** I checked whether `memset` could make the reader accept the tail. It cannot, because it gives a length of 0, not 8. I checked whether `OR_VALUE_ALIGNED_SIZE` could match the written size exactly. It does only when the key padding is 4.

No other candidates.

## Risks cleared
- **Misread key from wrong alignment:** cleared at level 3 for the in-page, spanning, TDE and compression paths (invariant 2).
- **Payloads with a different layout routed to the dumper:** cleared (invariant 1). Records of length 0 are now rejected safely.
- **Link failure in SA or server builds:** cleared at level 2.
- **HA behaviour change:** cleared at level 2. Only the static dumper changed.
- **Leak on the failure path:** none. Nothing is allocated before the early return.

## Hypotheses rejected
- **The serial tail breaks the parse:** rejected. The reader does not require the digest to be last.
- **`metadata_length > r.remaining` reads past the end:** rejected. The check is done before `*metadata` is used, and the dumper does not use `metadata` at all.
- **Inner key alignment breaks after the applier's `memcpy`:** rejected. The destination is a `malloc` buffer and the key starts 8-aligned at every stage.

## Open questions (older than this PR, outside its scope)
- `or_unpack_mem_value` calls `or_init (buf, ptr, 0)`, which sets no end pointer (`OR_INFINITE_POINTER`). If the key bytes are corrupt it can read past `key_length`. The applier and the RV dump have the same behaviour, and the brief already notes it. A fix would be a bounded unpack using `key_length`.
- `log_repl_data_dump` and `repl_data_insert_log_dump` now duplicate the same parse logic. This is style, not a defect.

## Commands run (outputs summarised)
- `git rev-parse HEAD` printed `5897202a99cb747c0396562c57eb3431c3aa41f0`. `git diff --stat <base> <head>` showed 1 file, +11/−4.
- `git log --oneline -S "CAST_BUFLEN (ptr - repl_rec->repl_data)" -- src/transaction/replication.c` returned `fcf619e9b6`. `git merge-base --is-ancestor fcf619e9b6 7ccb5bc8…` succeeded (it is an ancestor).
- `grep -rn "replication_key" --include=CMakeLists.txt .` found `cs/:314`, `cubrid/:338` and `sa/:365`.
- `grep -rn "define CUBRID_DEBUG|-DCUBRID_DEBUG|CUBRID_DEBUG=" …` found nothing.
- `grep -rn 'C\[%s\] K\[' src` found only `log_manager.c:6488`.
- `grep -rn "xlog_dump" src` outside log_manager.c found only `util_sa.c:1971`.
- No build was found in the checkout: `build_preset_debug_gcc` has no `libcubridsa.so`. So no probe was compiled, as the brief required.

## Coverage
Complete for invariants 1–5 at source level (levels 2–3). Nothing was run by me. SH-1 and the alignment fact are unproven by execution, and each has a cheapest check named above. Time used was about 25 minutes.
