# Coverage — PR #8847 re-review at `6143c6a29a62`

Owner for every row: coordinator (Claude Opus 5.5). Merge base `09a34bf50ca3`.

| Path / invariant | Scope | Evidence | Result | Remaining |
|---|---|---|---|---|
| `src/transaction/boot_sr.c` error path (`6bb7416f0c`) | HA-delay daemon stopped before `pgbuf_daemons_destroy` | boot_sr.c:2845-2865, thread_manager.cpp:206 | PE-1 resolved | HA runtime not exercised |
| `src/transaction/boot_sr.c` normal path | merged order with develop's bestspace changes | boot_sr.c:3164-3223 | holds | — |
| `src/transaction/log_manager.c` | comment fix (N-1); `log_daemons_destroy` unchanged | log_manager.c:2054-2066, 11257-11266 | N-1 resolved, N-2 open (nit) | — |
| `src/transaction/log_manager.h`, `src/storage/page_buffer.c` | unchanged since `d360869` | patch comparison | covered by previous review | — |
| Develop: heap-bestspace daemon (CBRD-27761) | page fixes / sysops vs the stop order | heap_file.c:23119-23246, boot_sr.c:2847/3169 | stopped before checkpoint and pgbuf | — |
| Develop: `logpb_checkpoint` → `heap_bestspace_checkpoint` | checkpoint now fixes map pages and logs | log_page_buffer.c:7510, heap_file.c:22141- | covered by the PR's order; PE-4 (pre-existing) | — |
| Develop: `heap_bsmap_repair_checkpoint` waker | new checkpoint waker | heap_file.c:18369-18451 | request worker, joined earlier; N-4 PR text | — |
| Develop: `log_run_deferred_restart_checkpoint` | boot-thread checkpoint | log_manager.c:1145-1184 | no daemon involved | — |
| Recovery / durability | `log_final` flush and shutdown mark | unchanged since previous review | holds (previous P1b) | — |
| HA / replication | no new log records; HA-delay stop moved earlier on error path | log_manager.c:11028-11060 | holds | HA config not run |
| CI | test_shell shard 15 failure | `cubrid-tc-health pr 8847` | 2 known cross-PR failures | — |
| Independent second review | — | — | not run (coordinator only, fan-out limited) | optional |
