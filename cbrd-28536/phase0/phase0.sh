#!/usr/bin/env bash
# CBRD-28536 POC Phase 0: find every REC_BIGONE write for a class other than the root class.
# Usage: phase0.sh PAGESIZE OUTDIR      (PAGESIZE = 4K | 16K)
# Requires the CBRD-28536-bigone-poc build in PATH (heap_poc_report_bigone).
set -uo pipefail

PAGESIZE=${1:?pagesize}
OUTDIR=${2:?outdir}
DB="p0${PAGESIZE,,}"
RUN="$OUTDIR/$DB"
rm -rf "${RUN:?}"
mkdir -p "$RUN/db"
export CUBRID_POC_BIGONE_LOG="$RUN/bigone.log"
: > "$CUBRID_POC_BIGONE_LOG"

log () { echo "[$(date +%T)] $DB: $*" >&2; }
mark () { echo "[CBRD-28536 STEP] $1" >> "$CUBRID_POC_BIGONE_LOG"; log "$1"; }
# random alphanumeric text: incompressible, so string compression cannot shrink it below the REC_BIGONE threshold
rep () { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$1"; }

cubrid server stop "$DB" > /dev/null 2>&1 || true
cubrid deletedb "$DB" > /dev/null 2>&1 || true

mark "createdb $PAGESIZE"
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=128M --log-volume-size=128M \
  -F "$RUN/db" -L "$RUN/db" "$DB" en_US > "$RUN/createdb.log" 2>&1 || log "createdb failed (see createdb.log)"

# ---- scenario SQL, one file per scenario
S="$RUN/sql"; mkdir -p "$S"

# 1. view with a 20KB query spec (_db_query_spec, class object)
echo "CREATE VIEW v_big AS SELECT '$(rep 20000 v)' AS c FROM db_root;" > "$S/01_view.sql"

# 2. trigger with a 20KB action (_db_trigger)
{ echo "CREATE TABLE trg_t (a INT);"
  echo "CREATE TRIGGER trg_big AFTER INSERT ON trg_t EXECUTE PRINT '$(rep 20000 t)';"
  echo "INSERT INTO trg_t VALUES (1);"; } > "$S/02_trigger.sql"

# 3. list partition with about 35KB of values (_db_partition, class object)
vals=""; for i in $(seq 1 2000); do vals+="'val-$(printf %010d "$i")',"; done; vals=${vals%,}
echo "CREATE TABLE part_t (c VARCHAR(32)) PARTITION BY LIST (c) (PARTITION p1 VALUES IN ($vals), PARTITION p2 VALUES IN ('zz'));" > "$S/03_partition.sql"

# 4. PL/CSQL procedure with about 30KB of source (_db_stored_procedure_code)
{ echo "CREATE OR REPLACE PROCEDURE sp_big () AS x VARCHAR(2000); BEGIN"
  for i in $(seq 1 20); do echo "  x := '$(rep 1500 s)';"; done
  echo "END;"; } > "$S/04_sp.sql"

# 5. 250 columns, each with a 1000B comment (class object, _db_attribute)
{ printf "CREATE TABLE wide_t ("
  for i in $(seq 1 250); do printf "c%d VARCHAR(10) COMMENT '%s'" "$i" "$(rep 1000 w)"; [ "$i" -lt 250 ] && printf ", "; done
  echo ");"; } > "$S/05_wide.sql"

# 6. class comment, serial comment, user comment at their maximum
{ echo "CREATE TABLE cmt_t (a INT) COMMENT '$(rep 2048 c)';"
  echo "CREATE SERIAL cmt_s COMMENT '$(rep 1024 c)';"
  echo "SELECT cmt_s.NEXT_VALUE FROM db_root;"
  echo "CREATE USER cmt_u COMMENT '$(rep 1024 c)';"; } > "$S/06_comments.sql"

# 7. histogram with 1000 buckets (_db_histogram; CBRD-28537 baseline)
{ echo "CREATE TABLE hist_t (a BIGINT, s VARCHAR(64));"
  echo "INSERT INTO hist_t SELECT CAST(LEVEL AS BIGINT) * 7919 % 1000003, 'key-' || LPAD(CAST(CAST(LEVEL AS BIGINT) * 104729 % 1000003 AS VARCHAR), 12, '0') FROM db_root CONNECT BY LEVEL <= 50000;"
  echo "UPDATE STATISTICS ON hist_t WITH FULLSCAN, 1000 BUCKETS;"; } > "$S/07_histogram.sql"

# 8. drop and alter paths: rewrite the big objects
{ echo "ALTER VIEW v_big AS SELECT '$(rep 21000 u)' AS c FROM db_root;"
  echo "ALTER TABLE wide_t ADD COLUMN c251 INT;"
  echo "DROP TRIGGER trg_big;"
  echo "DROP VIEW v_big;"
  echo "DROP TABLE part_t;"
  echo "DROP PROCEDURE sp_big;"; } > "$S/08_rewrite_drop.sql"

run_all () {
  local mode=$1 flag=$2
  for f in "$S"/*.sql; do
    mark "$mode $(basename "$f")"
    csql -u dba $flag "$DB" -i "$f" > "$RUN/$mode-$(basename "$f").out" 2>&1 || log "$mode $(basename "$f") returned $?"
  done
}

# ---- CS mode
mark "server start"
cubrid server start "$DB" > "$RUN/server.log" 2>&1 || log "server start failed"
run_all cs -C
# let vacuum process the deletes and MVCC updates before the server stops (Phase 3)
sleep "${SETTLE:-0}"
cubrid server stop "$DB" > /dev/null 2>&1

# ---- SA mode: recreate the database so the same objects are written by the standalone process
cubrid deletedb "$DB" > /dev/null 2>&1
rm -rf "${RUN:?}/db"; mkdir -p "$RUN/db"
mark "createdb $PAGESIZE (for SA)"
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=128M --log-volume-size=128M \
  -F "$RUN/db" -L "$RUN/db" "$DB" en_US > "$RUN/createdb-sa.log" 2>&1
run_all sa -S
cubrid deletedb "$DB" > /dev/null 2>&1

mark "done"
log "BIGONE lines: $(grep -c ' BIGONE\]' "$CUBRID_POC_BIGONE_LOG"), MVCC-BIGONE lines: $(grep -c 'MVCC-BIGONE\]' "$CUBRID_POC_BIGONE_LOG")"

cubrid master stop > /dev/null 2>&1 || true
