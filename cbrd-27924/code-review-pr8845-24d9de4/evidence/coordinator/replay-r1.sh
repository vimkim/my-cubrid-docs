#!/bin/bash
set -u
work=${1:?}; db=rvw8845r1
mkdir -p "$work/$db" && cd "$work" || exit 1
cubrid deletedb $db >/dev/null 2>&1 </dev/null
(cd "$work/$db" && cubrid createdb --db-volume-size=32M --log-volume-size=32M $db en_US.utf8) > createdb.log 2>&1 || { cat createdb.log; exit 1; }
csql -S -udba $db -c "create table p (id int primary key); insert into p values (1); create table ch (id int, pid int, foreign key (pid) references p(id)); commit;"
printf '%%class ch (id pid)\n1 1\n2 99\n3 1\n' > ch.obj
cubrid loaddb -S -udba -d ch.obj $db; echo "loaddb exit=$?"
csql -S -udba $db -c "alter table ch add column x int default 7"; echo "alter exit=$?"
cubrid compactdb -S -v $db dba.ch; echo "compactdb exit=$?"
csql -S -udba $db -c "select id, pid, x from ch order by id"
cubrid checkdb -S $db; echo "checkdb exit=$?"
cubrid deletedb $db </dev/null; echo "deletedb exit=$?"
