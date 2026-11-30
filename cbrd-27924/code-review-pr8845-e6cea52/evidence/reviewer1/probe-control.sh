#!/bin/bash
# probe: stale-error after dangling ref (F5) and orphan FK (F2) under compactdb -S
set -u
work=${1:?}
db=rvw8845db
mkdir -p "$work" && cd "$work" || exit 1
cubrid deletedb $db >/dev/null 2>&1 </dev/null
rm -rf "$work/$db"; mkdir -p "$work/$db"
(cd "$work/$db" && cubrid createdb --db-volume-size=32M --log-volume-size=32M $db en_US.utf8) > createdb.log 2>&1 || { cat createdb.log; exit 1; }
cat > setup1.sql <<'SQL'
create table r (id int) dont_reuse_oid;
insert into r values (1),(2);
create table o (id int, rf r);
insert into o (id, rf) select 1, x from r x where x.id = 1;
insert into o (id, rf) select 2, x from r x where x.id = 2;
insert into o (id, rf) select 3, x from r x where x.id = 2;
insert into o (id, rf) select 4, x from r x where x.id = 2;
commit;
-- control: no delete
alter table o add column c int default 5;
commit;
select id, rf, c from o order by id;
SQL
csql -S -udba $db -i setup1.sql > setup1.log 2>&1; echo "setup1 exit=$?" >> setup1.log
cubrid compactdb -S -v $db dba.o > compact_o.log 2>&1; echo "compact_o exit=$?" >> compact_o.log
csql -S -udba $db -c "select id, rf, c from o order by id" > after_o.log 2>&1
for f in setup1.log compact_o.log after_o.log; do echo "=== $f"; cat $f; done; exit 0
cat > setup2.sql <<'SQL'
create table p (id int primary key);
insert into p values (1);
create table ch (id int, pid int, foreign key (pid) references p(id));
commit;
SQL
csql -S -udba $db -i setup2.sql > setup2.log 2>&1; echo "setup2 exit=$?" >> setup2.log
cat > ch.obj <<'OBJ'
%class ch (id pid)
1 1
2 99
3 1
OBJ
cubrid loaddb -S -udba -d ch.obj $db > loaddb.log 2>&1; echo "loaddb exit=$?" >> loaddb.log
csql -S -udba $db -c "alter table ch add column x int default 7" > alter2.log 2>&1; echo "alter2 exit=$?" >> alter2.log
cubrid compactdb -S -v $db dba.ch > compact_ch.log 2>&1; echo "compact_ch exit=$?" >> compact_ch.log
csql -S -udba $db -c "select id, pid, x from ch order by id" > after_ch.log 2>&1
for f in setup1.log compact_o.log after_o.log; do echo "=== $f"; cat $f; done
