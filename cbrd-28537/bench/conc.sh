#!/usr/bin/env bash
# CBRD-28537 POC correctness stress: repeated UPDATE STATISTICS (OOS rewrite + vacuum reclaim) racing
# optimizer histogram loads (lockless catalog read, CBRD-28192), then checkdb.
# Usage: conc.sh PAGESIZE OUTDIR   (runs with CUBRID_POC_HISTOGRAM_OOS=1; DURATION seconds, default 120)
set -euo pipefail
PAGESIZE=${1:?pagesize}
OUTDIR=${2:?outdir}
DURATION=${DURATION:-120}
DB="hc${PAGESIZE,,}"
RUN="$OUTDIR/$DB"; DBDIR="${DBROOT:-$RUN}/$DB"
mkdir -p "$DBDIR"
q () { csql -u dba "$DB" -c "$1" 2>&1 || true; }

cubrid server stop "$DB" > /dev/null 2>&1 || true
cubrid deletedb "$DB" > /dev/null 2>&1 || true
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=256M --log-volume-size=256M \
  -F "$DBDIR" -L "$DBDIR" "$DB" en_US > "$RUN/createdb.log" 2>&1
CUBRID_POC_HISTOGRAM_OOS=1 cubrid server start "$DB" > "$RUN/server.log" 2>&1

q "CREATE TABLE t (a BIGINT, b BIGINT, s VARCHAR(64));
   INSERT INTO t SELECT LEVEL, (LEVEL * 7919) % 100003, 'key-' || LPAD(CAST(LEVEL AS VARCHAR), 12, '0') FROM db_root CONNECT BY LEVEL <= 50000;
   COMMIT;
   UPDATE STATISTICS ON t WITH FULLSCAN, 1000 BUCKETS;" > "$RUN/setup.log"

end=$(( $(date +%s) + DURATION ))
writer () {
  local n=0 b
  while [ "$(date +%s)" -lt "$end" ]; do
    b=$(( (n % 3 == 0) ? 1000 : (n % 3 == 1) ? 300 : 50 ))   # vary size: OOS chains of different lengths, and inline
    q "UPDATE STATISTICS ON t WITH FULLSCAN, $b BUCKETS;" >> "$RUN/writer.log"
    n=$((n + 1))
  done
  echo "writer_iters=$n" >> "$RUN/summary.txt"
}
reader () {
  local id=$1 n=0
  while [ "$(date +%s)" -lt "$end" ]; do
    q "SELECT /*+ RECOMPILE */ COUNT(*) FROM t WHERE a < 1000 AND b > 50 AND s > 'key-000000004';
       SELECT SUM(BIT_LENGTH(histogram_values)) FROM _db_histogram;" >> "$RUN/reader$id.log"
    n=$((n + 1))
  done
  echo "reader${id}_iters=$n" >> "$RUN/summary.txt"
}
: > "$RUN/summary.txt"
writer & reader 1 & reader 2 & reader 3 &
wait

grep -l "ERROR" "$RUN"/writer.log "$RUN"/reader*.log > "$RUN/error-files.txt" || true
grep -h "ERROR" "$RUN"/writer.log "$RUN"/reader*.log | sort | uniq -c > "$RUN/errors.txt" || true
q "SHOW HEAP CAPACITY OF _db_histogram; SHOW HEAP OOS OF _db_histogram;" > "$RUN/storage.log"
cubrid server stop "$DB" > /dev/null 2>&1
cubrid checkdb -S "$DB" > "$RUN/checkdb.log" 2>&1; echo "checkdb_exit=$?" >> "$RUN/summary.txt"
ls "$RUN"/../core* "$CUBRID"/core* 2>/dev/null >> "$RUN/summary.txt" || true
cat "$RUN/summary.txt"; echo "--- errors:"; cat "$RUN/errors.txt"
