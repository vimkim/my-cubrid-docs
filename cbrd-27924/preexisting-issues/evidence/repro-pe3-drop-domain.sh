#!/bin/bash
# PE3: compactdb -S after DROP TABLE of a class used as a column domain of a table
# that also has a BIT VARYING column. Debug builds abort at catalog_class.c:3375.
# Usage: repro-pe3-drop-domain.sh DBNAME [nodrop]
DB=${1:?db name}; MODE=${2:-drop}
cubrid deletedb "$DB" >/dev/null 2>&1
cubrid createdb --db-volume-size=64M --log-volume-size=64M "$DB" en_US.utf8 >/dev/null 2>&1 || { echo createdb_failed; exit 9; }
q() { csql -S -u dba "$DB" -c "$1" 2>&1 | grep -vE '^$|Committed|=== <Result|^Execute'; }
q "create table p (id int) dont_reuse_oid; insert into p values (1),(2),(3);
   create table b (k int, o p, v1 bit varying) dont_reuse_oid;
   insert into b select 1, p, cast('AA' as bit varying) from p where id = 2;"
[ "$MODE" = drop ] && q "drop table p;"
cubrid compactdb -S -v "$DB" > "$DB-compactdb.out" 2>&1; echo "compactdb_rc=$?"
grep -m1 -E 'Assertion|catalog_class' "$DB-compactdb.out"
echo '-- after compactdb'
q "select k, o, v1 from b;"
q "select attr_name, data_type, domain_class_name from db_attribute where class_name = 'b' order by def_order;"
cubrid checkdb -S "$DB" > "$DB-checkdb.out" 2>&1; echo "checkdb_rc=$?"
cubrid compactdb -S -v "$DB" > "$DB-compactdb2.out" 2>&1; echo "compactdb_second_rc=$?"
cubrid deletedb "$DB"
