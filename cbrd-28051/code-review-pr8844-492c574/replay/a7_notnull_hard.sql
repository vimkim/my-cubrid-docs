set system parameters 'add_column_update_hard_default=yes';
-- A7-6: ADD NOT NULL (hard default fill) + INHERIT that fits: accepted, existing row filled
create table h6_a (x bit(8));
create table h6_b (x bit(64));
create table h6_c under h6_a, h6_b (id int, v int) inherit x of h6_a;
insert into h6_c (id, v) values (1, 0);
alter table h6_c add attribute nn int not null inherit x of h6_b;
select 'A6_ROW', id, nn from h6_c;
select 'A6_X', prec, from_class_name from db_attribute where class_name = 'h6_c' and attr_name = 'x';
-- reject path with hard default fill
create table h7_a (x bit(8));
create table h7_b (x bit(1600));
create table h7_c under h7_a, h7_b (id int, v int, content bit varying storage force_inline) inherit x of h7_a;
insert into h7_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table h7_c add attribute nn int not null inherit x of h7_b;
select 'H7_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 'h7_c' and attr_name in ('x', 'nn') order by 2;
update h7_c set v = v + 1;
select 'H7_V', v from h7_c;
