#!/usr/bin/env bash
# CBRD-28536 POC baseline: storage form, WAL and page fetches of the system-class rows that Phase 0 found as
# REC_BIGONE (_db_query_spec, _db_trigger, _db_partition, _db_stored_procedure_code, _db_class).
# _db_histogram is measured by ../../cbrd-28537/bench/.
# Usage: catbench.sh PAGESIZE OUTDIR [LABEL]     (PAGESIZE = 4K | 16K, LABEL names the variant, default "base")
# Requires a CUBRID environment (CUBRID, PATH). CUBRID_POC_* variables in the environment reach the server.
# Tunables (env): N (10 objects per kind) NPART (3 partitioned tables) SETTLE (30 s for vacuum)
set -uo pipefail

PAGESIZE=${1:?pagesize}
OUTDIR=${2:?outdir}
LABEL=${3:-base}
N=${N:-10}
NPART=${NPART:-3}
SETTLE=${SETTLE:-30}

DB="cb${PAGESIZE,,}${LABEL}"
RUN="$OUTDIR/$DB"
rm -rf "${RUN:?}"
mkdir -p "$RUN/db" "$RUN/sql"
RES="$RUN/result.txt"
: > "$RES"

log () { echo "[$(date +%T)] $DB: $*" >&2; }
q () { csql -u dba "$DB" -c "$1" 2>&1 || true; }
qf () { csql -u dba "$DB" -i "$1" > "$2" 2>&1 || true; }
rec () { echo "$1=$2" | tee -a "$RES"; }
# random alphanumeric text: string compression cannot shrink it
rnd () { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$1"; }

# log append position in bytes (Current_append LSA of SHOW LOG HEADER)
lsa_bytes () {
  local f="$RUN/loghdr-$1.log" p o lps
  q "SHOW LOG HEADER;" > "$f"
  lps=$(awk "/'CUBRID\/LogActive'/ {print \$9}" "$f")
  IFS='|' read -r p o <<< "$(awk "/'CUBRID\/LogActive'/" "$f" | grep -o "'([0-9]*|[0-9]*)'" | head -1 | tr -d "'()")"
  echo $(( p * lps + o ))
}

# run SQL file NAME, record WAL KB per object (COUNT objects), immediately and after vacuum settles
write_step () {
  local name=$1 count=$2 b a s
  b=$(lsa_bytes "$name-before")
  qf "$RUN/sql/$name.sql" "$RUN/$name.out"
  a=$(lsa_bytes "$name-after")
  sleep "$SETTLE"
  s=$(lsa_bytes "$name-settled")
  rec "wal_${name}_kb_per" $(( (a - b) / 1024 / count ))
  rec "wal_${name}_settled_kb_per" $(( (s - b) / 1024 / count ))
  grep -q "ERROR" "$RUN/$name.out" && log "$name: errors, see $name.out"
}

storage () {
  local tag=$1 c
  for c in _db_query_spec _db_trigger _db_partition _db_stored_procedure_code _db_class; do
    q "SHOW HEAP CAPACITY OF $c;" > "$RUN/cap-$tag-$c.log"
    q "SHOW HEAP OOS OF $c;" > "$RUN/oos-$tag-$c.log"
    rec "heap_${tag}_${c}" "$(awk -v c="$c" '$0 ~ c {print "recs=" $6 ",overflowed=" $8 ",pages=" $9; exit}' "$RUN/cap-$tag-$c.log")"
    rec "oos_${tag}_${c}" "$(awk -v c="$c" '$0 ~ c {print "pages=" $9 ",recs=" $11; exit}' "$RUN/oos-$tag-$c.log")"
  done
}

# page fetches and I/O reads of one fresh csql session running SQL
delta () {
  local name=$1 sql=$2 f="$RUN/delta-$1.sql"
  printf 'SET @collect_exec_stats = 1;\n%s\nSHOW EXEC STATISTICS;\n' "$sql" > "$f"
  csql -u dba "$DB" -i "$f" > "$RUN/delta-$name.log" 2>&1 || true
  rec "fetch_${name}" "$(awk -F"'" '/data_page_fetches/ {gsub(/ /,"",$3); print $3}' "$RUN/delta-$name.log")"
  rec "ioread_${name}" "$(awk -F"'" '/data_page_ioreads/ {gsub(/ /,"",$3); print $3}' "$RUN/delta-$name.log")"
}

cubrid server stop "$DB" > /dev/null 2>&1 || true
cubrid deletedb "$DB" > /dev/null 2>&1 || true
log "createdb"
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=256M --log-volume-size=256M \
  -F "$RUN/db" -L "$RUN/db" "$DB" en_US > "$RUN/createdb.log" 2>&1
cubrid server start "$DB" > "$RUN/server.log" 2>&1

# ---- SQL for each kind of object
S="$RUN/sql"
: > "$S/view_create.sql"; : > "$S/view_alter.sql"
for i in $(seq 1 "$N"); do
  echo "CREATE VIEW v_big$i AS SELECT '$(rnd 20000)' AS c FROM db_root;" >> "$S/view_create.sql"
  echo "ALTER VIEW v_big$i AS SELECT '$(rnd 21000)' AS c FROM db_root;" >> "$S/view_alter.sql"
done
: > "$S/trigger_create.sql"; : > "$S/trigger_fire.sql"
for i in $(seq 1 "$N"); do
  echo "CREATE TABLE trg_t$i (a INT);" >> "$S/trigger_create.sql"
  echo "CREATE TRIGGER trg_big$i AFTER INSERT ON trg_t$i EXECUTE PRINT '$(rnd 20000)';" >> "$S/trigger_create.sql"
  echo "INSERT INTO trg_t$i VALUES (1);" >> "$S/trigger_fire.sql"
done
: > "$S/partition_create.sql"; : > "$S/partition_query.sql"
vals=""; for v in $(seq 1 2000); do vals+="'val-$(printf %010d "$v")',"; done; vals=${vals%,}
for i in $(seq 1 "$NPART"); do
  echo "CREATE TABLE part_t$i (c VARCHAR(32)) PARTITION BY LIST (c) (PARTITION p1 VALUES IN ($vals), PARTITION p2 VALUES IN ('zz'));" >> "$S/partition_create.sql"
  echo "SELECT COUNT(*) FROM part_t$i WHERE c = 'val-0000000005';" >> "$S/partition_query.sql"
done
: > "$S/sp_create.sql"; : > "$S/sp_call.sql"
for i in $(seq 1 "$N"); do
  { echo "CREATE OR REPLACE PROCEDURE sp_big$i () AS x VARCHAR(2000); BEGIN"
    for k in $(seq 1 20); do echo "  x := '$(rnd 1500)';"; done
    echo "END;"; } >> "$S/sp_create.sql"
  echo "CALL sp_big$i ();" >> "$S/sp_call.sql"
done
{ printf "CREATE TABLE wide_t ("
  for c in $(seq 1 250); do printf "c%d VARCHAR(10) COMMENT '%s'" "$c" "$(rnd 1000)"; [ "$c" -lt 250 ] && printf ", "; done
  echo ");"; } > "$S/wide_create.sql"
echo "ALTER TABLE wide_t ADD COLUMN c251 INT;" > "$S/wide_alter.sql"

# ---- writes: WAL per object
log "writes"
write_step view_create "$N"
write_step view_alter "$N"
write_step trigger_create "$N"
write_step partition_create "$NPART"
write_step sp_create "$N"
write_step wide_create 1
write_step wide_alter 1
storage after-writes

# ---- reads: fresh sessions, warm buffer (each statement once to warm, then measured)
reads () {
  local tag=$1
  delta "${tag}_qs_full" "SELECT SUM(LENGTH(spec)) FROM _db_query_spec;"
  delta "${tag}_qs_noval" "SELECT COUNT(class_of) FROM _db_query_spec;"
  delta "${tag}_trg_full" "SELECT SUM(LENGTH(action_definition)) FROM _db_trigger;"
  delta "${tag}_trg_noval" "SELECT COUNT(name) FROM _db_trigger;"
  delta "${tag}_trg_fire" "$(cat "$S/trigger_fire.sql")"
  delta "${tag}_part_noval" "SELECT COUNT(pname) FROM _db_partition;"
  delta "${tag}_part_query" "$(cat "$S/partition_query.sql")"
  delta "${tag}_sp_full" "SELECT SUM(LENGTH(scode)) FROM _db_stored_procedure_code;"
  delta "${tag}_sp_noval" "SELECT COUNT(name) FROM _db_stored_procedure_code;"
  delta "${tag}_sp_call" "$(cat "$S/sp_call.sql")"
  delta "${tag}_class_noval" "SELECT COUNT(class_name) FROM _db_class;"
}
log "warm reads"
reads warmup > /dev/null
reads warm

# ---- cold reads: restart the server so the buffer is empty
log "cold reads"
cubrid server stop "$DB" > /dev/null 2>&1
cubrid server start "$DB" >> "$RUN/server.log" 2>&1
reads cold

cubrid server stop "$DB" > /dev/null 2>&1
cubrid deletedb "$DB" > /dev/null 2>&1
log "done"
