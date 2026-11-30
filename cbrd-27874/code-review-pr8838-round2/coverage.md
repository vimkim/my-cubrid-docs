# Coverage: PR #8838 (CBRD-27874) at `0db6b0d5f3ed114230db013c2cd5b416ce5f8b56`

Base and merge base: `7bfcaf7c8c817e663b0e110f45d3857b0c3bf0f5`. The previously
reviewed head is `43ad462780e7167754ea6423d7a667c81904727c`, and `src/` is
identical to it.

| Path / invariant | Owner | Evidence | Result | Remaining action |
|---|---|---|---|---|
| `src/storage/heap_file.c` (midxkey VOT bounds, bridge) | Previous round: systems-storage (opus), concurrency-recovery-ha (sonnet), coordinator | Unchanged (`git diff --quiet 43ad462780 0db6b0d5f3 -- src`). Previous probes and the source trace apply. Head OOS suite 73/73. | Cleared | None |
| `src/transaction/locator_sr.c` (replica fixup VOT bounds, error contract) | Previous round: concurrency-recovery-ha, systems-storage | Unchanged. The new 4-byte test now passes the success and rejection paths. | Cleared | None |
| 4-byte offset VOT replica fixup (previous M-1) | coordinator | `ReplicaFixupHandlesFourByteVariableOffsetTable` passes on the head and SIGSEGVs on the base bodies | Resolved | None |
| Midxkey and replica truncation tests detect out-of-bounds reads without a sanitizer (previous M-2) | coordinator | Guard-page copies. Both tests SIGSEGV on the base bodies and pass on the head. | Resolved | None |
| `unit_tests/oos/test_oos_server.cpp` test delta (T1-T7) | coordinator | Source review plus execution | Correct | None |
| Concurrency, recovery, HA protocol | Previous round: concurrency-recovery-ha | No source change in this round | Not applicable / cleared previously | None |

No shared challenge was assigned in this round: the delta contains no
production code, and the previous round's shared challenge covered the
unchanged source.
