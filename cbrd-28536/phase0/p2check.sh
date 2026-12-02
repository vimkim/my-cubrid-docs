#!/usr/bin/env bash
# CBRD-28536 Phase 2 correctness: catcls rows in OOS stay readable and consistent across ALTER, restart, DROP, checkdb.
# Usage: p2check.sh PAGESIZE OUTDIR
set -uo pipefail
PAGESIZE=${1:?}; OUTDIR=${2:?}
DB="p2c${PAGESIZE,,}"; RUN="$OUTDIR/$DB"
rm -rf "${RUN:?}"; mkdir -p "$RUN/db"
rnd () { LC_ALL=C tr -dc 'A-Za-z0-9' < /dev/urandom | head -c "$1"; }
q () { csql -u dba "$DB" -c "$1" 2>&1; }
cubrid server stop "$DB" >/dev/null 2>&1; cubrid deletedb "$DB" >/dev/null 2>&1
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=128M --log-volume-size=128M \
  -F "$RUN/db" -L "$RUN/db" "$DB" en_US > "$RUN/createdb.log" 2>&1
cubrid server start "$DB" > "$RUN/server.log" 2>&1
V1=$(rnd 20000); V2=$(rnd 21000)
vals=""; for i in $(seq 1 2000); do vals+="'val-$(printf %010d "$i")',"; done; vals=${vals%,}
{ echo "CREATE VIEW v_big AS SELECT '$V1' AS c FROM db_root;"
  echo "CREATE TABLE part_t (c VARCHAR(32)) PARTITION BY LIST (c) (PARTITION p1 VALUES IN ($vals), PARTITION p2 VALUES IN ('zz'));"
  echo "INSERT INTO part_t VALUES ('val-0000001999'), ('zz');"
  printf "CREATE TABLE wide_t ("
  for i in $(seq 1 60); do printf "c%d VARCHAR(10) COMMENT '%s'" "$i" "$(rnd 1000)"; [ "$i" -lt 60 ] && printf ", "; done
  echo ");"
  echo "INSERT INTO wide_t (c1) VALUES ('x');"
  echo "UPDATE STATISTICS ON wide_t;"; } > "$RUN/setup.sql"
csql -u dba "$DB" -i "$RUN/setup.sql" > "$RUN/setup.out" 2>&1
check () {
  local tag=$1 exp=$2
  echo "-- $tag"
  q "SELECT LENGTH(c) = $exp FROM v_big;" | grep -E "^ +[01]$" | sed 's/^/view_len_ok=/'
  q "SELECT COUNT(*) FROM _db_query_spec q, _db_class c WHERE q.class_of = c AND c.class_name = 'v_big' AND LENGTH(q.spec) > $exp;" | grep -E "^ +[0-9]+$" | sed 's/^/qs_rows=/'
  q "SELECT COUNT(*) FROM part_t PARTITION (p1);" | grep -E "^ +[0-9]+$" | sed 's/^/p1_rows=/'
  q "SELECT COUNT(*) FROM part_t WHERE c = 'val-0000001999';" | grep -E "^ +[0-9]+$" | sed 's/^/pruned_rows=/'
  q "SELECT SUM(LENGTH(pvalues)) > 30000 FROM _db_partition WHERE class_of.class_name = 'part_t';" | grep -E "^ +[01]$" | sed 's/^/part_vals_ok=/'
  q "SELECT COUNT(*) FROM db_attribute WHERE class_name = 'wide_t' AND LENGTH(comment) = 1000;" | grep -E "^ +[0-9]+$" | sed 's/^/wide_comments=/'
  q "SELECT COUNT(*) FROM _db_class WHERE class_name IN ('v_big','part_t','wide_t');" | grep -E "^ +[0-9]+$" | sed 's/^/class_rows=/'
  for c in _db_query_spec _db_partition _db_class; do q "SHOW HEAP OOS OF $c;" | awk -v c="$c" '$0 ~ c {print "oos_" c "=pages:" $9 ",recs:" $11; exit}'; done
}
check created ${#V1}
q "ALTER VIEW v_big AS SELECT '$V2' AS c FROM db_root;" > "$RUN/alter.out"
q "ALTER TABLE wide_t ADD COLUMN c61 INT;" >> "$RUN/alter.out"
q "UPDATE STATISTICS ON wide_t, part_t;" >> "$RUN/alter.out"
check altered ${#V2}
cubrid server stop "$DB" >/dev/null 2>&1; cubrid server start "$DB" >> "$RUN/server.log" 2>&1
check restarted ${#V2}
q "DROP VIEW v_big; DROP TABLE part_t; DROP TABLE wide_t;" > "$RUN/drop.out"
echo "-- dropped"; q "SELECT COUNT(*) FROM _db_class WHERE class_name IN ('v_big','part_t','wide_t');" | grep -E "^ +[0-9]+$" | sed 's/^/class_rows=/'
sleep 15
cubrid server stop "$DB" >/dev/null 2>&1
cubrid checkdb -S "$DB" > "$RUN/checkdb.out" 2>&1; echo "checkdb_exit=$?"
grep -ci error "$RUN/setup.out" "$RUN/alter.out" "$RUN/drop.out"
cubrid deletedb "$DB" >/dev/null 2>&1
