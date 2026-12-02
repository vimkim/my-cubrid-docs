-- 1. subclass holds the FORCE_INLINE row; ALTER on its superclass adds a superclass
create table s_p (id int);
create table s_c under s_p (v int, content bit varying storage force_inline);
insert into s_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
create table s_w (pad bit(1600));
alter table s_p add superclass s_w;
select 'S1_PAD_COLS', count(*) from db_attribute where attr_name = 'pad' and class_name in ('s_p', 's_c');
update s_c set v = v + 1;
select 'S1_V', v from s_c;
-- 2. control: a widening that still fits is accepted and the row still updates
create table k_sub (id int, v int, content bit varying storage force_inline);
insert into k_sub values (1, 0, cast (repeat ('AA', 16100) as bit varying));
create table k_sup (pad bit(64));
alter table k_sub add superclass k_sup;
select 'K2_PAD_COLS', count(*) from db_attribute where class_name = 'k_sub' and attr_name = 'pad';
update k_sub set v = v + 1;
select 'K2_V', v from k_sub;
-- 3. DROP COLUMN of the superclass column a subclass resolved
create table da_a (x bit(8));
create table da_b (x bit(1600));
create table da_c under da_a, da_b (id int, v int, content bit varying storage force_inline) inherit x of da_a;
insert into da_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table da_a drop column x;
select 'D3_X', class_name, prec, from_class_name from db_attribute where class_name in ('da_a', 'da_c') and attr_name = 'x' order by 2;
update da_c set v = v + 1;
-- 4. RENAME COLUMN of the superclass column a subclass resolved
create table rn_a (x bit(8));
create table rn_b (x bit(1600));
create table rn_c under rn_a, rn_b (id int, v int, content bit varying storage force_inline) inherit x of rn_a;
insert into rn_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table rn_a rename column x as y;
select 'R4_X', class_name, attr_name, prec from db_attribute where class_name in ('rn_a', 'rn_c') and attr_name in ('x', 'y') order by 2, 3;
update rn_c set v = v + 1;
-- 5. ADD with an attached INHERIT resolution
create table ai_a (x bit(8));
create table ai_b (x bit(1600));
create table ai_c under ai_a, ai_b (id int, v int, content bit varying storage force_inline) inherit x of ai_a;
insert into ai_c (id, v, content) values (1, 0, cast (repeat ('AA', 16100) as bit varying));
alter table ai_c add attribute z int inherit x of ai_b;
select 'A5_COLS', attr_name, prec, from_class_name from db_attribute where class_name = 'ai_c' and attr_name in ('x', 'z') order by 2;
update ai_c set v = v + 1;
select 'A5_V', v from ai_c;
