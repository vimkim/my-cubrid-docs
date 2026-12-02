# Review report — CUBRID/cubrid#8805 [CBRD-28462] Compute the DWB block log2 page count without a float logarithm

Published copy. Reviewed head `fa0cdaa520b33a3c42c4cd5ba6e4a15d91a39fe2`, merge base `12fd5458b2aa95d60090e956c0f1249b7809070e`. Source: [double_write_buffer.cpp at head](https://github.com/CUBRID/cubrid/blob/fa0cdaa520b33a3c42c4cd5ba6e4a15d91a39fe2/src/storage/double_write_buffer.cpp#L1219-L1223).

Goal: review the PR at the pinned snapshot for code defects. Main result: **no confirmed findings**. The fix is exact and complete, and the root cause it describes was reproduced independently.

## Verdict and follow-up
- Verdict: **no-confirmed-findings**
- Follow-up review required: **no**. Head `fa0cdaa520b3` was unchanged when this report was written. Merge needs nothing more from this review. The TC Merge Gate is handled separately (see [tc-5233-review.md](tc-5233-review.md)).
- Snapshot: merge base `12fd5458b2aa` → head `fa0cdaa520b33a3c42c4cd5ba6e4a15d91a39fe2`. Only file: `src/storage/double_write_buffer.cpp` (+3/-2).

## Confirmed findings
None.

## Safety facts and effects outside the diff
- **What changed:** `dwb_Global.log2_num_block_pages` (`double_write_buffer.cpp:1223`) is now the exact log2. Before, it was 1 too small for 8192 pages per block. A block holds at most 32M / 4K = 8192 pages, so the only affected configuration is 4K pages, 32M and 1 block. In every other configuration the value is the same as before.
- **Root cause replayed by the coordinator:** see [evidence/float_log2_probe.cpp](evidence/float_log2_probe.cpp) and [evidence/float_log2_probe.out](evidence/float_log2_probe.out). With g++ 11.5, at -O0 and -O2, `(unsigned)(log((float)n)/log((float)2))` gives 12 for 8192 and 14 for 32768. Every other power of 2 from 2^0 to 2^24 is correct. `bit32_count_trailing_zeros` (`bit.c:321`) is exact for any nonzero power of 2.
- **Why the value is always a power of 2:** `dwb_power2_ceil` (:733) clamps the size to 512K..32M and the block count to 1..32, and rounds both to powers of 2. Page sizes are 4K..16K. So num_block_pages is a power of 2 from 1 to 8192, even in a release build where the assert is compiled out. A value of 0 cannot reach this line, because the loader returns false first.
- **Who reads the value:** only `DWB_GET_BLOCK_NO_FROM_POSITION` (:103), used by `dwb_add_page` (:2532) and `dwb_flush_force` (:3596, :3705). Before the fix, the block number from `>> log2` disagreed with the position from the `& (num_block_pages-1)` mask (:157). After the fix the two agree.
- **Restart and recovery:** DWB positions are kept in memory only. `dwb_load_and_recover_pages` builds its own single block from the page count and does not use log2. `dwb_recreate` calls create again, which recomputes the value. The disk format and parameters do not change.
- **Concurrency:** the value is written once in the create path, before the DWB is used. No new shared state.
- **Build:** no math call remains, so removing `<math.h>` is safe. `bit.c` is built in both targets that compile the DWB file (cubrid/CMakeLists.txt:80 and sa/CMakeLists.txt:70). gha-ci passed the debug and release builds at the pinned head.

## Coverage and verification
See [coverage.md](coverage.md). Checks run:
- Float-log probe (coordinator): mismatch reproduced at 8192 and 32768 only. Passed as expected.
- Source tracing (reviewer and coordinator): passed.
- Local compile: not run, because this worktree has no build directory. Existing CI covers it: build (debug) and build (release) passed at fa0cdaa520.
- CI at head (gh pr checks, read on 2026-12-02): all checks pass except `Check TC PRs`, which fails on the TC Merge Gate because draft TC PRs tc#4531 and private-ex#5233 are still open. That failure is expected until merge.
- Runtime repro of the createdb assert: not rerun. The author reports base debug 4 NOK and head debug 4 OK. The defect is deterministic, and the probe replays its arithmetic.

## Unverified risks and dropped candidates
- No material unverified risk.
- Dropped (reviewer): none. One unverified item, whether `bit.c` is compiled as C++ in the SA target, was resolved by the CI debug and release builds, which link the SA and server libraries.
- Nit, not posted: `#include "bit.h"` is out of alphabetical order with its neighbours.
- Pre-existing, informational: no unit test covers the 8192-pages-per-block configuration. The new shell TC (private-ex#5233) covers it in debug builds.

## Budget accounting
- Bounded small budget. 1 in-process reviewer (sonnet) with a target of about 15 tool calls: it used 13 tool calls and about 72k tokens (measured). The coordinator is Opus 5.5 on account ai3. Coordinator usage was not measured, roughly 15 tool calls. No hard cap was enforced.
- There was no second independent reviewer on the shared question. This was a deliberate cut for a tiny diff on low quota. The coordinator replayed the root cause itself instead.
