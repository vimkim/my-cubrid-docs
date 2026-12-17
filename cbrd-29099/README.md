# CBRD-29099

[CBRD-29099](https://jira.cubrid.org/browse/CBRD-29099): Epic for C/C++ mismatches that come from building CUBRID `.c` sources as C++ (`g++ -std=c++17`). The survey here (develop `ee957d8b63`, 2026-12-17) produced the Epic and Sub-tasks CBRD-29100..29110, plus CBRD-29111 (under CBRD-28952) and CBRD-29112 (under CBRD-28961). A header follow-up survey added CBRD-29138 and CBRD-29139. C++ exceptions are covered separately by [CBRD-29093](https://jira.cubrid.org/browse/CBRD-29093).

| File | What it contains | Created | Last modified | Why it was created |
| --- | --- | --- | --- | --- |
| [survey-report.md](survey-report.md) | Consolidated survey: build matrix, top findings, per-category counts, severity index, Epic split, corrections, JIRA key map | 2026-12-17 | 2026-12-17 | Evidence base for the CBRD-29099 Epic and its Sub-tasks |
| [evidence/A-build-matrix-abi.md](evidence/A-build-matrix-abi.md) | Area A: C vs C++ build matrix, ABI/layout/ODR, `extern "C"` and linkage findings | 2026-12-17 | 2026-12-17 | Detailed evidence behind A-1..A-14 |
| [evidence/B-memory-ops.md](evidence/B-memory-ops.md) | Area B: malloc/realloc/memset/memcpy on non-trivial C++ types, warning sweeps | 2026-12-17 | 2026-12-17 | Detailed evidence behind B-1..B-10 |
| [evidence/C-semantics-linkage.md](evidence/C-semantics-linkage.md) | Area C: longjmp, exit/static destructors, signals, unions, linkage, goto+RAII | 2026-12-17 | 2026-12-17 | Detailed evidence behind C-1..C-18 |
| [evidence/D-tooling.md](evidence/D-tooling.md) | Area D: cppcheck, GNU indent, clangd/clang-tidy, warning-flag blind spots | 2026-12-17 | 2026-12-17 | Detailed evidence behind D-1..D-9 |
| [headers-survey.md](headers-survey.md) | Header follow-up survey: ODR via LTO `-Wodr`, header internal linkage, keyword/std-name macros and include order; JIRA results | 2026-12-17 | 2026-12-17 | Evidence base for CBRD-29138, CBRD-29139 and the CBRD-29107/CBRD-29093 comments |
| [evidence/H1-odr.md](evidence/H1-odr.md) | Axis H1: LTO `-Wodr` per library and per process unit, inline-body comparison | 2026-12-17 | 2026-12-17 | Detailed evidence behind H1-1..H1-8 |
| [evidence/H2-header-linkage.md](evidence/H2-header-linkage.md) | Axis H2: header-scope objects with internal linkage, duplicate census | 2026-12-17 | 2026-12-17 | Detailed evidence behind H2-1..H2-6 |
| [evidence/H3-keyword-macros.md](evidence/H3-keyword-macros.md) | Axis H3: macros redefining keywords/std names, include-order compliance, server `new` | 2026-12-17 | 2026-12-17 | Detailed evidence behind H3-1..H3-11 |
