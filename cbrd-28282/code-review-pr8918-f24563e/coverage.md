# Coverage: CUBRID/cubrid#8918 and CUBRID/cubrid-testcases#4686

Snapshot:
- Engine: base `7787117b31720f9fe538a98c648a2424bacdfd87`, head `f24563e13f310d2c716d963c40c953179daaa655`.
- TC: base `434c7f48817c6c25ee6260146a5dcc942a5ed358`, head `eedf22485d5c199d7095e65ef131a2e10286b1a9`.

Report: [report.md](report.md).

## Paths and invariants

| Path / invariant | Primary reviewer | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/storage/btree.c` `btree_range_scan_compare_upper_key` hunk: compressed compare equals the uncompressed oracle | semantics (opus) | path argument (L3) + differential probes (L4) | correct | none |
| Partial, NULL, or sentinel upper keys; bound kinds (shared question) | semantics + callers-tc (independent) | both L3, same conclusion; static and 3-column probes (L4) | no regression | none |
| Consumers: `btree_apply_key_range_and_filter`, `btree_range_scan_find_upper_key_end` / `_at_slot`, MRO / covering / ILS / ISS, FK check | callers-tc (sonnet) | L2–L3 | consistent | FK path not executed (optional) |
| Prefix lifetime and latching (concurrency) | callers-tc | L3 (actors and latches) | no new dependency | concurrent DML not executed |
| Descending scans (`use_desc_index`) | semantics, callers-tc, verifier | L2 + L4 probes | correct | none |
| Performance of the extra compare | callers-tc | L3 source argument | not material | not measured |
| Runtime: TC at head and base; differential sweeps | verifier (sonnet) | L5 (running DB) | head PASS / base NOK; 0 / 807 mismatches at head | `ts` string table only partly swept |
| TC `cbrd_28282.sql` / `.answer`: placement, rules, answers, determinism, detection | callers-tc + verifier | rules-check replay; recomputed answers; base NOK run | sound; P3 / nit notes | none |
| Recovery | n/a | the change is a read-only comparison; it writes no log records or pages | not applicable | — |
| HA | n/a | it produces or consumes no replication items | not applicable | — |
