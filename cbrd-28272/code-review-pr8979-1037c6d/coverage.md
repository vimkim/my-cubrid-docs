# Coverage: CUBRID/cubrid#8979 delta (head 1037c6d97add276d38af6fbb2028ee9eb48bc27d)

| Path / invariant | Reviewer | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/query/serial.c` `serial_read_latched_row` and its 2 callers (80e40fa4) | combined (Opus) | source level 3; coordinator spot-check | correct, complete for NEXT VALUE / write-back readers | none |
| `src/storage/heap_file.c` PR hunks | combined | interdiff: textually identical to reviewed 23775ba7 | unchanged | none |
| Watched-page unfix sites (`pgbuf_ordered_fix`, `pgbuf_ordered_callback`) | combined | source level 3; `git grep 'page_was_unfixed = true'` | both set the flag | none |
| Error path cleanup and serial cache callers | combined | source level 2-3 | balanced, no cache corruption | runtime unproven (no builds) |
| Develop merge semantic conflicts (CBRD-26939, 28706, 28614, 28312) | combined | function md5 comparison + source | none | none |
| ALTER-path `keep_value` reader (outside delta) | combined | source level 3 | D1 P3 residual risk | optional follow-up |
| Recovery / HA | combined | source: refusal precedes any log record | not affected | none |
| TC private-ex#5487 | n/a | already APPROVED at current head 6e3b297e | out of scope | none |
