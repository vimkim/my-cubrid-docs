#!/usr/bin/env bash
# R-2 compactdb case on a develop RELEASE build (assert compiled out): what does redo leave behind?
P=/home/vimkim/temp/cbrd-28274-r2/probe
export INST=/home/vimkim/.cub/install/CBRD-28274-r2-develop-repro/release_gcc_nounit PORT=41373 POST_SLEEP=15
export MID_SA_CMD="cubrid compactdb -S -v r1109 dba.t dba.t__p__p0"
for n in 1 2; do $P/crash_case.sh dev_c_compact_release$n $P/c_compact_setup.sql $P/reorg.sql $P/check_c.sql; done
echo ALL_DONE
