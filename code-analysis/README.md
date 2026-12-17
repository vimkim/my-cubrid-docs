# CUBRID analysis library

Created: 2026-10-21. Last modified: 2026-12-17 (Asia/Seoul).

Start here for analyses of CUBRID subsystems and build tooling. Each report has
its own source revision and verification limits. Ticket-specific findings and
PR decisions remain in the relevant ticket directory.

| Topic | Entry point | What to read here |
| --- | --- | --- |
| Page buffer | [Page-buffer index](pgbuf/README.md) | Structures, fix/unfix, latches, replacement, durability, research, and presentations |
| Build and tooling | [Build index](build/README.md) | Compiler performance, third-party CI caches, and build coordination |
| Lock Manager and MVCC | [Lock Manager book, f30f1c2](lock-lock-manager-self-lock-mvcc-lock/f30f1c2_codex/index.html) | Resource identity, ownership, waiting, deadlocks, MVCC policy, and self-locks |
| Server-side loaddb locking | [Loaddb locking book, f11fc42](cbrd-27157-server-side-loaddb-locking-transaction-mvccid-self-lo/f11fc42_codex/index.html) | BU locks, transaction ownership, and MVCCID self-locks in CBRD-27157 |
| SX page latch and asynchronous I/O | [Codex report](cbrd-27196-sx-page-latch-aio-direct-i-o-cubrid/f799e05_codex/index.html), [Claude report](cbrd-27196-sx-page-latch-aio-direct-i-o-cubrid/f799e05_claude/index.html) | Revision-specific CBRD-27196 analysis and verification |
| OOS and vacuum | [OOS/vacuum book, 07fef9d](cbrd-26950-oos-vacuum-delete-overlap-oos-lsa-generation-id-vacuu/07fef9d_claude/index.html) | Overflow deletion, identity, lifecycle, and vacuum interaction |
| SP DML restrictions | [SP DML guard index](sp-dml-guard/README.md) | CAS callbacks, semantic statement ancestry, XASL metadata limits, and bounded TLA+ verification |
| Duplicated-code drift | [Clone drift index](clone-drift/README.md) | Copies where a fix reached only one side (CBRD-28080 class), found with PMD CPD and same-name function pairs |
| Formal-method tools | [Formal-methods index](formal-methods/README.md) | Z3 BitVec spike on local storage arithmetic, comparison with CBMC and TLA+, and the adoption verdict |
| CI failure triage | [CI failure triage index](ci-failure-triage/README.md) | Failed TC history/flakiness triage workflow (`cubrid-ci`, `cubrid-tcc`, `cubrid-tcr`) and internal shared service proposal |
| Storage, MVCC, log architecture and Active-Active | [Storage/AA redesign proposal](../cubrid-storage-aa-redesign/README.md) | Architecture audit of storage, vacuum/MVCC and logging/HA at dd84074ab8, Active-Active model choice, and the Phase 0/A/B/C roadmap (Korean) |
| Static analysis | [Static analysis index](static-analysis/README.md) | Multi-tool static analysis survey, `src/transaction/` pilot benchmarks, verified sample findings, and Phase 2 SARIF/triage workflow |
| C++ exception boundaries | [C++ exception index](cpp-exception/README.md) | Where `std::bad_alloc` and other C++ exceptions can escape C error-code interfaces (phase 1: `src/storage` at ee957d8b63), and the catch / pre-allocation boundary design |

The former top-level `pgbuf-analysis/` and `build-analysis/` collections moved to
`pgbuf/` and `build/` on 2026-10-21. Existing report names and historical findings
were preserved. Page-buffer books already under `code-analysis/` remain at
their established paths and are linked from the page-buffer index.

Follow [repository guidance](../AGENTS.md#where-documents-belong) when adding or
revising an analysis.
