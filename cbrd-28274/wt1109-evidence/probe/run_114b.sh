#!/usr/bin/env bash
P=/home/vimkim/temp/cbrd-28274-r2/probe
INST=/home/vimkim/.cub/install/CBRD-28274-d2b-114-repro/debug_gcc PORT=41372 HDRCHECK=$P/hdr_d114.sql PRE_GDB=$P/hdr_114.gdb RESTART_GDB=$P/hdr_114.gdb AFTER_GDB=$P/hdr_114.gdb POST_SLEEP=15 \
  PRESLEEP=20 MID_SQL=$P/d114_change.sql CRASH_SLEEP=20 \
  $P/crash_case.sh r114_d $P/d114_setup.sql $P/d_reorg_fill.sql $P/check_d114.sql
echo ALL_DONE
