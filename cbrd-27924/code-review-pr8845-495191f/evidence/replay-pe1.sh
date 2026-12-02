#!/bin/bash
# PE1: shared attribute referencing a deleted object. Usage: W=<env> replay-pe1.sh DB
cd $CUBRID_DATABASES || exit 9; DB=$1
$W cubrid deletedb $DB >/dev/null 2>&1
$W cubrid createdb --db-volume-size=64M --log-volume-size=64M $DB en_US.utf8 >/dev/null 2>&1 || exit 9
q() { $W csql -S -u dba $DB -c "$1" 2>&1 | grep -vE "^$|Committed|=== <Result|^Execute"; }
q "create table ps (id int) dont_reuse_oid; insert into ps values (1),(2),(3); create class sh (id int, so ps shared null); insert into sh (id) values (1); update sh set so = (select x from ps x where x.id = 2);" | grep -i error
q "delete from ps where id = 2;"
$W cubrid compactdb -S $DB > $DB-c.out 2>&1; echo compact_rc=$?
q "insert into ps values (4),(5),(6),(7);" > /dev/null
q "select id, so.id as so_id from sh;"
$W cubrid deletedb $DB
