# Coverage — CUBRID/cubrid#8846 @ 0dd59712ff60

| Path / invariant | Primary | Second | Required verification |
|---|---|---|---|
| `page_buffer.c` pgbuf_discard_page hunk (removed `set_waiter_exists`) | concurrency (opus) | systems-storage (sonnet) | source trace of flush wait/retry/interrupt path |
| waiter_exists protocol: all readers/writers (fix CAS, unlatch, assert in pgbuf_block_bcb, stranded-bit heal) | concurrency | — | lines cited per reader |
| Shared Q1: does any reader of waiter_exists / wait queue rely on discard's set (victim protection, invalid list, wakeup)? | concurrency (opus) | systems-storage (sonnet) | independent answers |
| pgbuf_discard_page callers and "no fix on destroyed file" contract | systems-storage | — | caller trace |
| Durability (flush finishes before sector unreserve), WAL, redo/undo | systems-storage (recovery role) | — | code-based applicability |
| HA / replication | systems-storage | — | N/A expected: in-memory BCB flag only, no log/protocol change |
| Develop drift (#8753 CBRD-28379 etc.) interaction | concurrency | coordinator | git show + merge-tree |

## Results
| Row | Result | Evidence |
|---|---|---|
| discard hunk | pass, both reviewers | reviewer reports S5/S6, Q2 |
| waiter_exists readers | pass, level 3 | concurrency S1, systems-storage Q1 table |
| Shared Q1 | both independent: no reliance (opus + sonnet) | S1/S3 in both reports |
| callers / contract | pass at level 2; btree-drop vs vacuum ordering not traced (pre-existing contract) | systems-storage Q2 |
| durability / WAL | N/A, unchanged | systems-storage Q3 |
| HA | N/A, in-memory bit only | systems-storage Q3 |
| develop drift | consistent; merge-tree clean | concurrency S8 + coordinator |
Not run: build, runtime interleaving probe (budget).
