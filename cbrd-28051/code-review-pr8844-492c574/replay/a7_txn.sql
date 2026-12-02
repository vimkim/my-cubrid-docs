-- A7-7 (no autocommit): work before a rejected ADD+INHERIT survives; the ALTER leaves nothing
create table t7_a (x bit(8));
create table t7_b (x bit(1600));
create table t7_c under t7_a, t7_b (id int, v int, content bit varying storage force_inline) inherit x of t7_a;
insert into t7_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
commit;
insert into t7_c (id, v) values (2, 0);
alter table t7_c add attribute z int inherit x of t7_b;
select 'T7_ROWS_BEFORE_COMMIT', count(*) from t7_c;
commit;
select 'T7_ROWS_AFTER_COMMIT', count(*) from t7_c;
select 'T7_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 't7_c' and attr_name in ('x', 'z') order by 2;
update t7_c set v = v + 1;
commit;
select 'T7_V', id, v from t7_c order by 2;
