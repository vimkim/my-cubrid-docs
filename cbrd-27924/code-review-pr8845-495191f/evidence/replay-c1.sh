#!/bin/bash
# R2 probe: reference to an instance of a DROPPED dont_reuse_oid class (heap file marked deleted until compactdb pass 3).
# usage: probe-dropclass.sh DB MODE   MODE=plain (no rejected row) | bigone (b row 1 rejected -> pass 2 skipped, pass 3 runs)
export CUBRID_DATABASES=/mnt/nvme/data-5/tmp/claude-1000/-home-vimkim-gh-cb-CBRD-27924-pr-8845/1b720a19-f4eb-4034-84ce-f57026f61bdb/scratchpad/dbs-coord
export CUBRID_TMP=/run/user/1000/rv8845b/coord
W=${W:-/home/vimkim/.local/state/cubrid-code-review/runs/pr-8845-495191f6e1/coordinator/env.sh}
DB=$1; MODE=$2
cd $CUBRID_DATABASES || exit 9
$W cubrid deletedb $DB >/dev/null 2>&1
$W cubrid createdb --db-volume-size=64M --log-volume-size=64M $DB en_US.utf8 >/dev/null 2>&1 || { echo createdb failed; exit 9; }
q() { $W csql -S -u dba $DB -c "$1" 2>&1 | grep -vE "^$|Committed|=== <Result|^Execute"; }
q "create table p (id int) dont_reuse_oid; insert into p values (1),(2),(3);
create table b (k int, o object, s set(object), v1 bit varying storage force_inline, v2 bit varying storage force_inline) dont_reuse_oid;
insert into b (k,o,s,v1,v2) select 1, p, set{p}, cast(repeat('AA',7000) as bit varying), cast(repeat('BB',7000) as bit varying) from p where id=2;
insert into b (k,o,s,v1,v2) select 2, p, set{p}, cast('AA' as bit varying), cast('BB' as bit varying) from p where id=3;" | grep -iE "error|before"
if [ "$MODE" = bigone ] || [ "$MODE" = bigone-nofilereclaim ]; then
 q "alter table b add column pad bit varying storage force_inline default cast(repeat('CC', 5000) as bit varying);" | grep -iE "error|before"
fi
echo "--- drop table p"; q "drop table p;"
echo "--- before compact"; q "select k, o from b order by k;"
$W cubrid diagdb -d 2 $DB 2>&1 | grep -c " HEAP " | sed 's/^/heap files before compact: /'
echo "--- compactdb -S -v"
if [ "$MODE" = bigone-nofilereclaim ]; then
  # CONTROL: gdb makes file_tracker_reclaim_marked_deleted () return NO_ERROR without destroying the dropped heap file
  $W gdb -batch -ex 'set confirm off' -ex 'set breakpoint pending on' -ex 'break file_tracker_reclaim_marked_deleted' -ex 'run' -ex 'return 0' -ex 'continue' --args cub_admin compactdb -S -v $DB > $DB-compact.out 2>&1; echo compact_rc=$?
else
  $W cubrid compactdb -S -v $DB > $DB-compact.out 2>&1; echo compact_rc=$?
fi
 grep -E "Couldn't|oid:|Only|skipped|Pass|processed" $DB-compact.out
$W cubrid diagdb -d 2 $DB 2>&1 | grep -c " HEAP " | sed 's/^/heap files after compact: /'
echo "--- after compact: create z reusing freed pages"
q "create table z (id int, pad varchar(100)) dont_reuse_oid;
insert into z select rownum, 'zzz' from db_class a, db_class b limit 3000;" | grep -iE "error"
q "select k, o from b order by k;"
q "select b.k, x from b, table(b.s) t(x) order by 1;"
q "select b.k, z.id zid, z.pad from b, z where b.o = z order by 1;"
q "select b.k, z.id zid from b, table(b.s) t(x), z where x = z order by 1;"
echo "--- OIDs"; q "select b.k, b.o, (select min(z) from z where id=1) z_id1 from b order by 1;" | head -8
$W cubrid checkdb -S $DB > $DB-checkdb.out 2>&1; echo checkdb_rc=$?; tail -3 $DB-checkdb.out
