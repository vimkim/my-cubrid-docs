#!/usr/bin/env bash
# Generate the HA test SQL (random alphanumeric text so compression cannot shrink it).
set -euo pipefail
OUT=${1:?out dir}
rnd() { python3 -c 'import random,string,sys; print("".join(random.choices(string.ascii_letters+string.digits,k=int(sys.argv[1]))),end="")' "$1"; }
{
  echo "create table t (id int auto_increment primary key, v varchar(100));"
  echo "create serial s1 start with 1 increment by 1 comment '$(rnd 1024)';"
  echo "create serial s2 start with 100 increment by 3 cache 5 comment '$(rnd 1024)';"
  echo "create serial s3 comment '$(rnd 1024)';"
  echo "create serial s_short comment 'short';"
  echo "commit;"
  for i in $(seq 1 30); do
    echo "insert into t (v) values ('r' || to_char(s1.next_value) || '-' || to_char(s2.next_value) || '-' || to_char(s_short.next_value));"
    echo "commit;"
  done
  echo "select s3.next_value from db_root;"
  echo "commit;"
  echo "alter serial s1 increment by 5 comment '$(rnd 1020)';"
  echo "commit;"
  for i in $(seq 1 10); do echo "select s1.next_value, s2.next_value from db_root;"; done
  echo "commit;"
  echo "drop serial s3;"
  echo "commit;"
  # Other catalog rows that Phase 0 found as REC_BIGONE (catcls and workspace paths)
  echo "create table big_base (a int, b varchar(10));"
  echo "create view v_big as select a, b from big_base where b <> '$(rnd 20000)';"
  echo "alter view v_big as select a, b from big_base where b <> '$(rnd 21000)';"
  echo "create trigger trg_big before insert on big_base execute print '$(rnd 20000)';"
  cols=""
  for c in $(seq 1 250); do cols+="${cols:+, }c$c int comment '$(rnd 1000)'"; done
  echo "create table wide ($cols);"
  echo "alter table wide add column c251 int comment '$(rnd 1000)';"
  vals=""
  for p in $(seq 1 2000); do vals+="${vals:+,}$p"; done
  echo "create table pt (a int, b int) partition by list (a) (partition p0 values in ($vals));"
  echo "commit;"
  echo "update statistics on big_base with fullscan;"
  echo "commit;"
} > "$OUT/test.sql"
cat > "$OUT/verify.sql" <<'SQL'
select name, current_val, increment_val, started, cyclic, cached_num, length(comment), md5(comment) from db_serial order by name;
select count(*), max(id), md5(group_concat(v order by id separator ',')) from t;
select vclass_name, length(vclass_def) from db_vclass where vclass_name = 'v_big';
select name, length(action_definition) from db_trigger where name = 'trg_big';
select count(*), md5(group_concat(attr_name || ':' || ifnull(comment,'') order by def_order separator ',')) from db_attribute where class_name = 'wide';
select class_name, partition_name, length(partition_class_name) from db_partition where class_name = 'pt';
select length(comment) from db_class where class_name = 'wide';
SQL
