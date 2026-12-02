#!/usr/bin/env bash
# R-2 on develop via an existing user REC_BIGONE source: SA compactdb (CBRD-27924) rewrites lazy-default rows without the OOS layout.
P=/home/vimkim/temp/cbrd-28274-r2/probe
export INST=/home/vimkim/.cub/install/CBRD-28274-r2-develop-repro/debug_gcc_nounit PORT=${PORT:-41303}
G=$P/hdr_develop.gdb
export HDRCHECK=$P/hdr_c.sql PRE_GDB=$G RESTART_GDB=$G AFTER_GDB=$G POST_SLEEP=15
export MID_SA_CMD="cubrid compactdb -S -v r1109 dba.t dba.t__p__p0"
${LABEL_PREFIX:+}$P/crash_case.sh ${LABEL:-dev_c_compact} $P/c_compact_setup.sql $P/reorg.sql $P/check_c.sql
echo ALL_DONE
