#!/usr/bin/env bash
# CS crash/restart probe for #1109 (R-2 / D-2b). Adapted from
# /home/vimkim/temp/cubrid-reviews/pr-8690-delta-20261127/verify/probe/crash_case.sh
# Usage: crash_case.sh LABEL SETUP.sql CRASH.sql CHECK.sql
# Env: INST (install dir, required), PORT, PRESLEEP (after setup), MID_SQL (+MID_SLEEP: SQL run after PRESLEEP, e.g. ALTER CHANGE),
#      CRASH_SLEEP (after CRASH.sql commit, before kill -9), PRE_GDB/RESTART_GDB/AFTER_GDB (SA header reads), HDRCHECK,
#      POST_SLEEP (after restart, before stop)
set -u
LABEL=$1; SETUP=$2; CRASH=$3; CHECK=$4
INST=${INST:?}
R=/home/vimkim/temp/cbrd-28274-r2
W=$R/run/$LABEL
O=$R/out/$LABEL
PORT=${PORT:-41301}
for v in $(env | sed -n 's/^\(CUBRID[A-Z0-9_]*\)=.*/\1/p'); do unset "$v"; done
export CUBRID=$INST CUBRID_DATABASES=$W/databases CUBRID_TMP=$W/tmp CUBRID_CONF_FILE=$W/cubrid.conf
export PATH=$INST/bin:/usr/bin:/bin LD_LIBRARY_PATH=$INST/lib
ulimit -c 0
rm -rf "${W:?}" "${O:?}"
mkdir -p "$W/databases" "$W/tmp" "$W/db" "$O"
cat > "$W/cubrid.conf" <<CONF
[service]
service=server
[common]
cubrid_port_id=$PORT
data_buffer_size=64M
log_buffer_size=16M
max_clients=10
stored_procedure=no
ha_mode=off
auto_restart_server=no
error_log=$O/cub.err
CONF
DB=r1109
step() { echo "### $*" >> "$O/steps.log"; }
run() { local name=$1; shift; step "$name: $*"; "$@" < /dev/null > "$O/$name.out" 2>&1; local rc=$?; echo "$name exit=$rc" >> "$O/steps.log"; return $rc; }
spid() { pgrep -u "$(id -u)" -f "cub_server $DB\$" | while read -r p; do tr '\0' '\n' < /proc/$p/environ 2>/dev/null | grep -qx "CUBRID_TMP=$W/tmp" && echo "$p"; done | head -1; }
cd "$W/db"
step "install=$INST version=$(cubrid_rel 2>&1 | grep -m1 CUBRID)"
run createdb cubrid createdb -F "$W/db" -L "$W/db" --db-volume-size=64M --log-volume-size=32M $DB en_US.utf8
run master_start setsid -w cubrid service start
run server_start setsid -w cubrid server start $DB
run setup csql -C -u dba -i "$SETUP" $DB
if [ "${PRESLEEP:-0}" -gt 0 ]; then step "sleep $PRESLEEP"; sleep "$PRESLEEP"; fi
if [ -n "${MID_SA_CMD:-}" ]; then
  run mid_sa_server_stop cubrid server stop $DB
  run mid_sa bash -c "$MID_SA_CMD"
  run mid_sa_server_start setsid -w cubrid server start $DB
  if [ "${MID_SA_SLEEP:-0}" -gt 0 ]; then step "sleep $MID_SA_SLEEP"; sleep "$MID_SA_SLEEP"; fi
fi
if [ -n "${MID_SQL:-}" ]; then
  run mid csql -C -u dba -i "$MID_SQL" $DB
  if [ "${MID_SLEEP:-0}" -gt 0 ]; then step "sleep $MID_SLEEP"; sleep "$MID_SLEEP"; fi
fi
if [ -n "${PRE_GDB:-}" ]; then
  run pre_server_stop cubrid server stop $DB
  run sa_gdb_pre gdb -batch -x "$PRE_GDB" --args csql -S --skip-vacuum -u dba -i "${HDRCHECK:-$CHECK}" $DB
  run pre_server_start setsid -w cubrid server start $DB
fi
run crash csql -C -u dba -i "$CRASH" $DB
if [ "${CRASH_SLEEP:-0}" -gt 0 ]; then step "sleep $CRASH_SLEEP"; sleep "$CRASH_SLEEP"; fi
run pre csql -C -u dba -i "$CHECK" $DB
SPID=$(spid)
if [ -n "${NO_KILL:-}" ]; then run clean_stop cubrid server stop $DB; else
step "kill -9 server pid=$SPID"; kill -9 "$SPID"; echo "kill exit=$?" >> "$O/steps.log"; fi
sleep 2
if [ -n "${RESTART_GDB:-}" ]; then
  run sa_gdb_restart gdb -batch -x "$RESTART_GDB" --args csql -S --skip-vacuum -u dba -i "${HDRCHECK:-$CHECK}" $DB
fi
run server_restart setsid -w cubrid server start $DB
run post csql -C -u dba -i "$CHECK" $DB
run checkdb cubrid checkdb -C $DB
if diff <(grep -v -E 'sec\)|^$' "$O/pre.out") <(grep -v -E 'sec\)|^$' "$O/post.out") > "$O/pre_post.diff"; then echo "PRE_POST_IDENTICAL" >> "$O/steps.log"; else echo "PRE_POST_DIFFER" >> "$O/steps.log"; fi
if [ -n "${POST_SLEEP:-}" ]; then step "sleep $POST_SLEEP"; sleep "$POST_SLEEP"; fi
SPID=$(spid); [ -n "$SPID" ] && run server_stop cubrid server stop $DB
if [ -n "${AFTER_GDB:-}" ]; then
  run sa_gdb_after gdb -batch -x "$AFTER_GDB" --args csql -S --skip-vacuum -u dba -i "${HDRCHECK:-$CHECK}" $DB
  run sa_checkdb cubrid checkdb -S $DB
fi
run master_stop cubrid service stop
grep -n -i -E 'assert|signal|internal error|not vacuumed|crash|-1179' "$O"/cub.err* "$O"/*.out 2>/dev/null | head -40 > "$O/alarms.txt"
cat "$O/steps.log"
