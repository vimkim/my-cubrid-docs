-- control 1: plain ADD NOT NULL without INHERIT on a single table
create table c1 (id int);
insert into c1 values (1);
alter table c1 add attribute nn int not null;
select 'C1_ROW', id, nn from c1;
-- control 2: plain ADD NOT NULL without INHERIT on a multiple-inheritance subclass
create table c2_a (x bit(8));
create table c2_b (x bit(64));
create table c2_c under c2_a, c2_b (id int) inherit x of c2_a;
insert into c2_c (id) values (1);
alter table c2_c add attribute nn int not null;
select 'C2_ROW', id, nn from c2_c;
-- control 3: ADD NOT NULL + INHERIT with no widening (same x size)
create table c3_a (x bit(8));
create table c3_b (x bit(8));
create table c3_c under c3_a, c3_b (id int) inherit x of c3_a;
insert into c3_c (id) values (1);
alter table c3_c add attribute nn int not null inherit x of c3_b;
select 'C3_ROW', id, nn from c3_c;
select 'C3_X', from_class_name from db_attribute where class_name = 'c3_c' and attr_name = 'x';
