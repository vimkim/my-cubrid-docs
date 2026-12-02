-- A7-1: ADD + INHERIT that widens past the limit: rejected, no new column, x unchanged, row still updatable
create table b1_a (x bit(8));
create table b1_b (x bit(1600));
create table b1_c under b1_a, b1_b (id int, v int, content bit varying storage force_inline) inherit x of b1_a;
insert into b1_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table b1_c add attribute z int inherit x of b1_b;
select 'A1_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 'b1_c' and attr_name in ('x', 'z') order by 2;
update b1_c set v = v + 1;
select 'A1_V', v from b1_c;
-- A7-2: ADD + INHERIT whose widening fits: accepted
create table b2_a (x bit(8));
create table b2_b (x bit(64));
create table b2_c under b2_a, b2_b (id int, v int, content bit varying storage force_inline) inherit x of b2_a;
insert into b2_c (id, v, content) values (1, 0, cast (repeat ('AA', 100) as bit varying));
alter table b2_c add attribute z int inherit x of b2_b;
select 'A2_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 'b2_c' and attr_name in ('x', 'z') order by 2;
update b2_c set v = v + 1, z = 7;
select 'A2_V', v, z from b2_c;
-- A7-3: ADD + INHERIT on a class whose subclass has the big FORCE_INLINE row: rejected
create table b3_a (x bit(8));
create table b3_b (x bit(1600));
create table b3_c under b3_a, b3_b (id int) inherit x of b3_a;
create table b3_d under b3_c (v int, content bit varying storage force_inline);
insert into b3_d (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table b3_c add attribute z int inherit x of b3_b;
select 'A3_COLS', class_name, attr_name, prec, from_class_name from db_attribute where class_name in ('b3_c', 'b3_d') and attr_name in ('x', 'z') order by 2, 3;
update b3_d set v = v + 1;
select 'A3_V', v from b3_d;
-- A7-4: ADD whose own new column overflows, with INHERIT attached: rejected by the ADD check
create table b4_a (x bit(8));
create table b4_b (x bit(16));
create table b4_c under b4_a, b4_b (id int, v int, content bit varying storage force_inline) inherit x of b4_a;
insert into b4_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table b4_c add attribute z bit(1600) inherit x of b4_b;
select 'A4_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 'b4_c' and attr_name in ('x', 'z') order by 2;
update b4_c set v = v + 1;
select 'A4_V', v from b4_c;
-- A7-5: ADD CLASS ATTRIBUTE + INHERIT widening past the limit: rejected, class attribute not added
create table b5_a (x bit(8));
create table b5_b (x bit(1600));
create table b5_c under b5_a, b5_b (id int, v int, content bit varying storage force_inline) inherit x of b5_a;
insert into b5_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table b5_c add class attribute ca int inherit x of b5_b;
select 'A5_COLS', attr_name, attr_type, prec, from_class_name from db_attribute where class_name = 'b5_c' and attr_name in ('x', 'ca') order by 2;
update b5_c set v = v + 1;
select 'A5_V', v from b5_c;
-- A7-6: ADD NOT NULL (hard default fill) + INHERIT that fits: accepted, existing row filled
create table b6_a (x bit(8));
create table b6_b (x bit(64));
create table b6_c under b6_a, b6_b (id int, v int) inherit x of b6_a;
insert into b6_c (id, v) values (1, 0);
alter table b6_c add attribute nn int not null inherit x of b6_b;
select 'A6_ROW', id, nn from b6_c;
select 'A6_X', prec, from_class_name from db_attribute where class_name = 'b6_c' and attr_name = 'x';
