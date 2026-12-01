#!/usr/bin/env bash
# CBRD-28537 POC bench: _db_histogram.histogram_values stored as REC_BIGONE/inline (mode 0) vs OOS (mode 1).
# Usage: bench.sh MODE PAGESIZE BUCKETS OUTDIR
#   MODE      0 = baseline (system class exclusion kept), 1 = CUBRID_POC_HISTOGRAM_OOS=1
#   PAGESIZE  4K | 16K
#   BUCKETS   histogram bucket count (300 = default, 1000 = max)
# Requires a CUBRID environment (CUBRID, PATH) built from the CBRD-28537 POC branch.
# Tunables (env): NTABLES (5) NROWS (100000) READ_ITERS (300) UPD_ITERS (10)
set -euo pipefail

MODE=${1:?mode}
PAGESIZE=${2:?pagesize}
BUCKETS=${3:?buckets}
OUTDIR=${4:?outdir}
NTABLES=${NTABLES:-5}
NROWS=${NROWS:-100000}
READ_ITERS=${READ_ITERS:-300}
UPD_ITERS=${UPD_ITERS:-10}

DB="h${PAGESIZE,,}m${MODE}b${BUCKETS}"
RUN="$OUTDIR/$DB"
DBDIR="${DBROOT:-$RUN}/$DB"
mkdir -p "$RUN" "$DBDIR"
RES="$RUN/result.txt"
: > "$RES"

log () { echo "[$(date +%T)] $DB: $*" >&2; }
now_ns () { date +%s%N; }
q () { csql -u dba "$DB" -c "$1" 2>&1 || true; }
qf () { csql -u dba "$DB" -i "$1" > /dev/null 2>&1; }
rec () { echo "$1=$2" | tee -a "$RES"; }

cleanup () {
  cubrid server stop "$DB" > /dev/null 2>&1 || true
  cubrid deletedb "$DB" > /dev/null 2>&1 || true
}
cleanup

log "createdb"
cubrid createdb --db-page-size="$PAGESIZE" --log-page-size="$PAGESIZE" --db-volume-size=256M --log-volume-size=256M \
  -F "$DBDIR" -L "$DBDIR" "$DB" en_US > "$RUN/createdb.log" 2>&1

log "server start (CUBRID_POC_HISTOGRAM_OOS=$MODE)"
CUBRID_POC_HISTOGRAM_OOS=$MODE cubrid server start "$DB" > "$RUN/server.log" 2>&1

# ---- schema + data: 16 BIGINT + 4 VARCHAR columns per table, all values distinct
cols=""; sel=""
for i in $(seq 1 16); do cols+="b$i BIGINT, "; sel+="(CAST(LEVEL AS BIGINT) * $((i * 7919)) + $i) % 1000003, "; done
for i in $(seq 1 4); do cols+="s$i VARCHAR(64), "; sel+="'key-$i-' || LPAD(CAST((CAST(LEVEL AS BIGINT) * $((i * 104729))) % 1000003 AS VARCHAR), 12, '0'), "; done
cols=${cols%, }; sel=${sel%, }
SQL="$RUN/load.sql"
: > "$SQL"
for t in $(seq 1 "$NTABLES"); do
  echo "CREATE TABLE t$t ($cols);" >> "$SQL"
  echo "INSERT INTO t$t SELECT $sel FROM db_root CONNECT BY LEVEL <= $NROWS;" >> "$SQL"
done
echo "COMMIT;" >> "$SQL"
log "load"
csql -u dba "$DB" -i "$SQL" > "$RUN/load.log" 2>&1

tables=$(seq -s, -f 't%g' 1 "$NTABLES")

# ---- first UPDATE STATISTICS creates the histograms
log "update statistics (create)"
t0=$(now_ns)
q "UPDATE STATISTICS ON $tables WITH FULLSCAN, $BUCKETS BUCKETS;" > "$RUN/ups-create.log"
t1=$(now_ns)
rec ups_create_ms $(( (t1 - t0) / 1000000 ))

storage () {
  local tag=$1
  q "SHOW HEAP CAPACITY OF _db_histogram;" > "$RUN/cap-$tag.log"
  q "SHOW HEAP OOS OF _db_histogram;" > "$RUN/oos-$tag.log"
  q "SELECT COUNT(*), MIN(BIT_LENGTH(histogram_values))/8, MAX(BIT_LENGTH(histogram_values))/8, AVG(BIT_LENGTH(histogram_values))/8 FROM _db_histogram;" > "$RUN/len-$tag.log"
}
storage after-create

# ---- (b) repeated UPDATE STATISTICS: time and WAL bytes
q "SHOW LOG HEADER;" > "$RUN/loghdr-before.log"
t0=$(now_ns)
for i in $(seq 1 "$UPD_ITERS"); do
  q "UPDATE STATISTICS ON $tables WITH FULLSCAN, $BUCKETS BUCKETS;" > /dev/null
done
t1=$(now_ns)
q "SHOW LOG HEADER;" > "$RUN/loghdr-after.log"
rec ups_repeat_total_ms $(( (t1 - t0) / 1000000 ))
rec ups_repeat_per_ms $(( (t1 - t0) / 1000000 / UPD_ITERS ))
storage after-repeat
# WAL bytes of the repeated updates: Current_append LSA difference (pageid|offset) x log page size
wal () { awk "/'CUBRID\/LogActive'/" "$1" | grep -o "'([0-9]*|[0-9]*)'" | head -1 | tr -d "'()" ; }
lps=$(awk "/'CUBRID\/LogActive'/ {print \$9}" "$RUN/loghdr-before.log")
IFS='|' read -r bp bo <<< "$(wal "$RUN/loghdr-before.log")"
IFS='|' read -r ap ao <<< "$(wal "$RUN/loghdr-after.log")"
rec ups_repeat_wal_kb_per $(( ((ap - bp) * lps + (ao - bo)) / 1024 / UPD_ITERS ))
# vacuum reclaims the old versions (overflow pages / OOS chains) after the updates; count its WAL too
SETTLE=${SETTLE:-30}
sleep "$SETTLE"
q "SHOW LOG HEADER;" > "$RUN/loghdr-settled.log"
storage settled
IFS='|' read -r sp so <<< "$(wal "$RUN/loghdr-settled.log")"
rec ups_repeat_wal_settled_kb_per $(( ((sp - bp) * lps + (so - bo)) / 1024 / UPD_ITERS ))
for tag in after-create after-repeat settled; do
  read -r nrec novf npages <<< "$(awk '/_db_histogram/ {print $6, $8, $9}' "$RUN/cap-$tag.log")"
  read -r opages orecs <<< "$(awk '/_db_histogram/ {print $9, $11}' "$RUN/oos-$tag.log")"
  rec "heap_recs_${tag}" "$nrec"; rec "heap_overflowed_${tag}" "$novf"; rec "heap_pages_${tag}" "$npages"
  rec "oos_pages_${tag}" "$opages"; rec "oos_recs_${tag}" "$orecs"
done
rec hist_avg_bytes "$(awk 'f{print int($4); exit} /====/{f=1}' "$RUN/len-after-create.log")"

# ---- (a)/(c) reads, warm buffer
mkreads () {
  local file=$1 stmt=$2
  : > "$file"
  for i in $(seq 1 "$READ_ITERS"); do echo "$stmt" >> "$file"; done
}
FULL="$RUN/read-full.sql"; NOVAL="$RUN/read-noval.sql"; ONE="$RUN/read-one.sql"
mkreads "$FULL" "SELECT SUM(BIT_LENGTH(histogram_values)) FROM _db_histogram;"
mkreads "$NOVAL" "SELECT COUNT(null_frequency) FROM _db_histogram;"
mkreads "$ONE" "SELECT BIT_LENGTH(histogram_values) FROM _db_histogram WHERE class_of = (SELECT class_of FROM _db_class WHERE class_name = 't1') AND key_attr = 'b1';"
qf "$FULL"   # warm-up
for kind in full noval one; do
  f="$RUN/read-$kind.sql"
  t0=$(now_ns); qf "$f"; t1=$(now_ns)
  rec "read_${kind}_ms" $(( (t1 - t0) / 1000000 ))
done

# ---- page fetches: session exec statistics of one fresh csql session (statements read from a file)
delta () {   # delta NAME SQL
  local name=$1 sql=$2 f="$RUN/delta-$1.sql"
  printf 'SET @collect_exec_stats = 1;\n%s\nSET OPTIMIZATION LEVEL 1;\nSHOW EXEC STATISTICS;\n' "$sql" > "$f"
  csql -u dba "$DB" -i "$f" > "$RUN/delta-$name.log" 2>&1 || true
  rec "fetch_${name}" "$(awk -F"'" '/data_page_fetches/ {gsub(/ /,"",$3); print $3}' "$RUN/delta-$name.log")"
  rec "ioread_${name}" "$(awk -F"'" '/data_page_ioreads/ {gsub(/ /,"",$3); print $3}' "$RUN/delta-$name.log")"
}
OPT="SET OPTIMIZATION LEVEL 2;"
for t in $(seq 1 "$NTABLES"); do OPT+=$'\n'"SELECT COUNT(*) FROM t$t WHERE b1 < 5000 AND b2 > 100 AND s1 > 'key-1-0000005';"; done
for kind in full noval one; do delta "$kind" "$(head -1 "$RUN/read-$kind.sql")"; done
delta opt "$OPT"

# ---- optimizer path timing: fresh sessions that compile (not execute) a query on every table, vs. control
SESS=${SESS:-30}
t0=$(now_ns); for i in $(seq 1 "$SESS"); do csql -u dba "$DB" -c "SET OPTIMIZATION LEVEL 2; SELECT 1;" > /dev/null 2>&1 || true; done; t1=$(now_ns)
t2=$(now_ns); for i in $(seq 1 "$SESS"); do csql -u dba "$DB" -c "$OPT" > /dev/null 2>&1 || true; done; t3=$(now_ns)
rec opt_session_us $(( ((t3 - t2) - (t1 - t0)) / SESS / 1000 ))

# ---- cold read: restart server, then read every histogram value once / compile once
for kind in full opt; do
  cubrid server stop "$DB" > /dev/null 2>&1 || true
  CUBRID_POC_HISTOGRAM_OOS=$MODE cubrid server start "$DB" > /dev/null 2>&1 || true
  if [ "$kind" = full ]; then delta "cold_full" "$(head -1 "$FULL")"; else delta "cold_opt" "$OPT"; fi
done

cubrid server stop "$DB" > /dev/null 2>&1 || true
[ "${KEEP_DB:-0}" = 1 ] || cubrid deletedb "$DB" > /dev/null 2>&1 || true
log "done -> $RES"
