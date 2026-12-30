#!/bin/bash
# Common helpers of the delta-3 probes for CUBRID/cubrid#9103 head 7dfcf87ce8c8 (debug_gcc, SA mode).
set -u
PROBE_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export CUBRID=${PROBE_CUBRID:-/path/to/head/debug/install}
export PATH=$CUBRID/bin:$PATH LD_LIBRARY_PATH=$CUBRID/lib:$CUBRID/cci/lib
unset LD_PRELOAD

log () { echo "== $*"; }

setup () # <case name> <db name>
{
  W=$PROBE_ROOT/work/$1
  db=$2
  rm -rf "${W:?}"
  A=$W/vol_a B=$W/vol_b BK=$W/bk SAVED=$W/saved
  mkdir -p "$A" "$BK" "$SAVED" "$W/databases"
  export CUBRID_DATABASES=$W/databases
  touch "$CUBRID_DATABASES/databases.txt"
  cd "$W" || exit 3
  (cd "$A" && cubrid createdb --db-volume-size=20M --log-volume-size=20M "$db" en_US > "$W/createdb.log" 2>&1 < /dev/null)
  log "createdb rc=$?"
  csql -S -u dba "$db" > "$W/prep.log" 2>&1 <<'SQL'
create table t (id int primary key, v varchar(300));
insert into t select rownum, 'before backup' from db_class a, db_class b limit 1000;
SQL
  cubrid backupdb -S -D "$BK" "$db" > "$W/backup.log" 2>&1 < /dev/null
  log "backupdb rc=$?"
}

save_logs () { cp -p "$A/${db}"_lg* "$SAVED/"; cp -p "$A/${db}_bkvinf" "$SAVED/"; }

to_b () # point databases.txt at B and put the saved logs there
{
  sed -i "/^$db[[:space:]]/s|$A|$B|g" "$CUBRID_DATABASES/databases.txt"
  rm -rf "${B:?}"
  mkdir -p "$B"
  cp -p "$SAVED"/* "$B/"
}

fp () # fingerprint of A/x001: inode, mtime, size, md5
{
  if [ -e "$A/${db}_x001" ]; then
    echo "$(stat -c 'inode=%i mtime=%Y size=%s' "$A/${db}_x001") md5=$(md5sum < "$A/${db}_x001" | cut -c1-12)"
  else
    echo absent
  fi
}

run_gdb () # <command file> <output> <program and arguments>
{
  local cmd=$1 out=$2
  shift 2
  timeout 900 gdb -nx -batch -x "$cmd" --args "$@" > "$out" 2>&1 < /dev/null
}

count_rows () # <tag>
{
  timeout 600 csql -S -u dba "$db" -c "select count(*) from t" > "$W/$1.log" 2>&1 < /dev/null
  log "$1: csql rc=$? rows=$(grep -E '^ +[0-9]+ *$' "$W/$1.log" | tr -d ' ' | head -1) err=$(grep -iE 'error|restore' "$W/$1.log" | head -2 | tr '\n' ' ')"
}

check_db () # <tag>
{
  timeout 900 cubrid checkdb -S "$db" > "$W/$1.log" 2>&1 < /dev/null
  log "$1: checkdb rc=$?"
}

vols () { timeout 300 cubrid spacedb -S "$db" 2>&1 < /dev/null | grep -E '_x00|/cv' | sed "s|$W|<w>|"; }

# Rows after the backup, then an addvoldb session that dies in log_final () with its log and log header on disk:
# is_shutdown stays 0 and the header checkpoint precedes RVDK_NEWVOL of x001.
crash_after_auto_extend ()
{
  csql -S -u dba "$db" >> "$W/prep.log" 2>&1 <<'SQL'
insert into t select 1000 + rownum, 'after backup' from db_class a, db_class b, db_class c limit 30000;
SQL
  cat > "$W/crash.gdb" <<'G'
set pagination off
set breakpoint pending on
break log_final
run
while log_Gl.loghdr_pgptr == 0
  continue
end
call (void) logpb_flush_pages_direct (thread_p)
call (void) logpb_flush_header (thread_p)
printf "ORIG crash: chkpt_lsa=%lld|%d is_shutdown=%d\n", (long long) log_Gl.hdr.chkpt_lsa.pageid, (int) log_Gl.hdr.chkpt_lsa.offset, (int) log_Gl.hdr.is_shutdown
kill
G
  run_gdb "$W/crash.gdb" "$W/crash.log" "$CUBRID/bin/cub_admin" addvoldb -S -p data --db-volume-size=20M "$db"
  grep -E 'ORIG|rror' "$W/crash.log" | head -5
  ls -l "$A" | awk '/_x00/ {print $5, $9}'
}
