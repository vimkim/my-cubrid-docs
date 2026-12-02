-- 6. DROP of a plain FORCE_INLINE table with a large row
create table dp_plain (id int, content bit varying storage force_inline);
insert into dp_plain values (1, cast (repeat ('AA', 16100) as bit varying));
drop table dp_plain;
select 'D6_LEFT', count(*) from db_class where class_name = 'dp_plain';
-- 7. DROP of a superclass and its subclass in one statement
create table dp_p (id int);
create table dp_c under dp_p (content bit varying storage force_inline);
insert into dp_c values (1, cast (repeat ('AA', 16100) as bit varying));
drop table dp_p, dp_c;
select 'D7_LEFT', count(*) from db_class where class_name in ('dp_p', 'dp_c');
-- 8. DROP of a partitioned FORCE_INLINE table
create table dp_part (id int, content bit varying storage force_inline) partition by hash (id) partitions 3;
insert into dp_part values (1, cast (repeat ('AA', 16100) as bit varying)), (2, cast (repeat ('AA', 16100) as bit varying));
drop table dp_part;
select 'D8_LEFT', count(*) from db_class where class_name like 'dp_part%';
-- 9. DROP VIEW, DROP IF EXISTS of a missing table, DROP of a missing table
create table dv_t (a int);
create view dv_v as select a from dv_t;
drop view dv_v;
drop table if exists no_such_table_a5;
drop table no_such_table_a5;
select 'D9_LEFT', count(*) from db_class where class_name in ('dv_v', 'dv_t');
-- 10. a rejected DROP of a superclass listed with another table restores both
create table dm_a (x bit(8));
create table dm_b (x bit(1600));
create table dm_c under dm_a, dm_b (id int, v int, content bit varying storage force_inline) inherit x of dm_a;
insert into dm_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
create table dm_other (q int);
insert into dm_other values (7);
drop table dm_other, dm_a;
select 'D10_LEFT', class_name from db_class where class_name in ('dm_a', 'dm_b', 'dm_c', 'dm_other') order by 2;
select 'D10_OTHER', q from dm_other;
select 'D10_X', prec, from_class_name from db_attribute where class_name = 'dm_c' and attr_name = 'x';
update dm_c set v = v + 1;
select 'D10_V', v from dm_c;
