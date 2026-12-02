#!/bin/bash
# PE1: a SHARED attribute that references a deleted DONT_REUSE_OID instance keeps
# the reference through compactdb -S (also checks a CLASS ATTRIBUTE); after pass 2 frees the slot, a new row reuses it.
# Usage: repro-pe1-shared-ref.sh DBNAME   (CUBRID environment loaded; run in CUBRID_DATABASES)
DB=${1:?db name}
cubrid deletedb "$DB" >/dev/null 2>&1
cubrid createdb --db-volume-size=64M --log-volume-size=64M "$DB" en_US.utf8 >/dev/null 2>&1 || { echo createdb_failed; exit 9; }
q() { csql -S -u dba "$DB" -c "$1" 2>&1 | grep -vE '^$|Committed|=== <Result|^Execute'; }
q "create table ps (id int) dont_reuse_oid; insert into ps values (1),(2),(3);
   create class sh (id int, so ps shared null); insert into sh (id) values (1);
   update sh set so = (select x from ps x where x.id = 2);
   create class ca class attribute (co ps) (id int); insert into ca values (1);
   update class ca set co = (select x from ps x where x.id = 2);"
echo '-- before delete'; q "select id, so.id as so_id from sh;"; q "select co.id as co_id from class ca;"
q "delete from ps where id = 2;"
echo '-- after delete (expected: so_id NULL, co_id NULL)'; q "select id, so.id as so_id from sh;"; q "select co.id as co_id from class ca;"
cubrid compactdb -S -v "$DB" > "$DB-compactdb.out" 2>&1; echo "compactdb_rc=$?"
q "insert into ps values (4),(5),(6),(7);" >/dev/null
echo '-- after compactdb + insert 4..7 (expected: so_id NULL, co_id NULL)'; q "select id, so.id as so_id from sh;"; q "select co.id as co_id from class ca;"
cubrid checkdb -S "$DB" >/dev/null 2>&1; echo "checkdb_rc=$?"
cubrid deletedb "$DB"
