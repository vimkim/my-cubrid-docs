# Static analysis

Created: 2026-12-15. Last modified: 2026-12-15 (Asia/Seoul).

Multi-tool static analysis survey, pilot measurements, reproducible execution guides, and triage methodology for the CUBRID C/C++ engine (`src/`).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [survey.md](survey.md) | 5-tool pilot benchmark on `src/transaction/` (`dd84074ab8`), desk survey of 4 additional tools, verified findings, Phase 2 adoption verdict, and SARIF/JIRA workflow | 2026-12-15 | 2026-12-15 | Establish tool selection, noise filters, and triage criteria before full `src/` scans |
| [CBRD-28952-scan-report.md](CBRD-28952-scan-report.md) | Full `src/` 4-tool scan metrics (`b6b1a0b827`, 560 TUs), cross-tool overlap, deduplicated Wave 1 (37 Tier 1 clusters) & Wave 2 (Tier 2 bundles), Suspicious & FP summaries | 2026-12-15 | 2026-12-15 | Record complete `CBRD-28952` Phase 2 scan evidence and JIRA bug-filing inventory |
