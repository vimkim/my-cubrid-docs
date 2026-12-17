#!/usr/bin/env bash
# Runtime fault-injection check for CBRD-29094 (CUBRID/cubrid branch CBRD-29094, commit 314b906265).
#
# What it checks, on a scratch database:
#   A  without fault injection: cleanfiledb -l / default / -c, backupdb -t 3 succeed.
#   B  fault_injection_ids=200005 (a file tracker walk insert throws std::bad_alloc):
#      cleanfiledb (default list mode) fails with "Out of virtual memory" (from commit dbb0e0042f; before it,
#      the list was cut short and the exit code was 0), cleanfiledb -c fails with "Out of virtual memory", the server stays up, and a
#      CREATE TABLE / CREATE INDEX right after succeeds (the tracker page latch was released).
#   C  fault_injection_ids=100103 (the last backup read task allocation fails):
#      backupdb -t 3 fails with "Out of virtual memory" and the server stays up.
#   D  without fault injection: backupdb, then restoredb, then a query succeed. No core file.
#
# Requirements:
#   - A debug build of the branch (FI_TEST is compiled out of release builds), installed,
#     with CUBRID and CUBRID_DATABASES set for that install (for example with the worktree's direnv).
#   - The script DELETES and recreates database $DB under $CUBRID_DATABASES. Use a scratch install.
#   - Fault injection is set at run time with SET SYSTEM PARAMETERS; cubrid.conf is only cleaned.
#
# Usage: DB=exdb29094 OUT=./fi-out bash fi-runtime-check.sh 2>&1 | tee fi-runtime-check.log
# Observed result on 2026-12-17: see pr-context.md (Verification evidence, Publication record, Revision 2).
set -u
: "${CUBRID:?set CUBRID to the debug install}"
: "${CUBRID_DATABASES:?set CUBRID_DATABASES}"
DB=${DB:-exdb29094}
OUT=$(realpath -m "${OUT:-./fi-out}")
mkdir -p "$OUT"
CONF=$CUBRID/conf/cubrid.conf
step () { echo; echo "===== $*"; }
srv_alive () { cubrid server status 2>&1 | grep -q "Server $DB" && echo "server $DB: RUNNING" || echo "server $DB: NOT RUNNING"; }
set_fi () {
  sed -i '/^fault_injection_ids/d' "$CONF"
  [ -n "$1" ] && sed -i "/^\[common\]/a fault_injection_ids=$1" "$CONF"
  grep -n '^fault_injection_ids' "$CONF" || echo "(no fault_injection_ids)"
}

cd "$CUBRID_DATABASES" || exit 1
cubrid server stop $DB >/dev/null 2>&1
cubrid deletedb $DB >/dev/null 2>&1
rm -rf "${CUBRID_DATABASES:?}/$DB"
mkdir -p "$DB" && cd "$DB" || exit 1
step "createdb"; cubrid createdb $DB en_US.utf8; echo "rc=$?"
set_fi ""
step "server start"; cubrid server start $DB; echo "rc=$?"
step "schema"; csql -u dba $DB -c "create table t1 (a int primary key, b varchar(100)); insert into t1 select rownum, 'x' from db_class a, db_class b limit 2000; create table t2 (a int); create index i2 on t2(a); drop table t2;" ; echo "rc=$?"

step "A1 normal: cleanfiledb -C -l (list all)"; cubrid cleanfiledb -C -l $DB > $OUT/a1.out 2>&1; echo "rc=$?"; wc -l < $OUT/a1.out
step "A2 normal: cleanfiledb -C (invalid only dump)"; cubrid cleanfiledb -C $DB 2>&1 | tail -5; echo "rc=${PIPESTATUS[0]}"
step "A3 normal: cleanfiledb -C -c (collect + clean)"; cubrid cleanfiledb -C -c $DB 2>&1 | tail -5; echo "rc=${PIPESTATUS[0]}"
step "A4 normal: backupdb -C -t 3"; mkdir -p $OUT/bk; rm -f $OUT/bk/*; cubrid backupdb -C -t 3 -D $OUT/bk $DB 2>&1 | tail -3; echo "rc=${PIPESTATUS[0]}"; ls $OUT/bk | head
srv_alive

step "B: fault_injection_ids=200005 (tracker set insert throws std::bad_alloc)"
csql -u dba $DB -c "set system parameters 'fault_injection_ids=200005'"; srv_alive
step "B1 FI: cleanfiledb -C (dump path, READ-latched tracker)"; timeout 60 cubrid cleanfiledb -C $DB 2>&1 | tail -5; echo "rc=${PIPESTATUS[0]}"
srv_alive
step "B2 FI: cleanfiledb -C -c (collect path, WRITE-latched tracker)"; timeout 60 cubrid cleanfiledb -C -c $DB 2>&1 | tail -5; echo "rc=${PIPESTATUS[0]}"
srv_alive
step "B3 tracker latch released: create table + index right after (file create takes the tracker)"; timeout 60 csql -u dba $DB -c "create table t3 (a int primary key, b int); create index i3 on t3(b); insert into t3 values (1, 1); select count(*) from t3;"; echo "rc=$?"
srv_alive
step "B4 server error log lines for the injected failure"; grep -h -B1 -iE 'out of virtual memory|fault injection' $CUBRID/log/server/${DB}_latest.err 2>/dev/null | tail -12

step "C: fault_injection_ids=100103 (last backup read task allocation fails)"
csql -u dba $DB -c "set system parameters 'fault_injection_ids=100103'"; srv_alive
step "C1 FI: backupdb -C -t 3"; rm -f $OUT/bk/*; timeout 120 cubrid backupdb -C -t 3 -D $OUT/bk $DB 2>&1 | tail -4; echo "rc=${PIPESTATUS[0]}"
srv_alive
step "C1b server error log"; grep -h -B1 -iE 'out of virtual memory|fault injection' $CUBRID/log/server/${DB}_latest.err 2>/dev/null | tail -6
step "C2 server still serves"; timeout 60 csql -u dba $DB -c "select count(*) from t1;"; echo "rc=$?"

step "D: FI off, backup then SA restore"
# The run-time value cannot be set back to empty; a restart drops it (cubrid.conf has no fault_injection_ids).
cubrid server stop $DB >/dev/null 2>&1; cubrid server start $DB >/dev/null 2>&1; srv_alive
rm -f $OUT/bk/*; cubrid backupdb -C -t 3 -D $OUT/bk $DB 2>&1 | tail -2; echo "backup rc=${PIPESTATUS[0]}"
cubrid server stop $DB >/dev/null 2>&1
cubrid restoredb -B $OUT/bk $DB 2>&1 | tail -3; echo "restore rc=${PIPESTATUS[0]}"
cubrid server start $DB >/dev/null 2>&1; csql -u dba $DB -c "select count(*) from t1;"; echo "rc=$?"
cubrid server stop $DB >/dev/null 2>&1
set_fi ""
step "core files"; ls -la $CUBRID_DATABASES/$DB/core* $CUBRID/log/coredump 2>/dev/null | head; echo "(end of core listing)"
