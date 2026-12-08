-- X1: single-column PK followed by a secondary index; OOS payload (base logged the secondary index value as the OOS item key)
drop table if exists t_x1;
create table t_x1 (id int primary key, tag int, v bit varying);
create index i_x1_tag on t_x1 (tag);
insert into t_x1 values (1000, 77, cast(repeat('ab', 5000) as bit varying));
update t_x1 set tag = 78 where id = 1000;
-- X2: composite PK + FK on the same columns declared before the PK (INSERT/DELETE path shares the btree?)
drop table if exists t_x2c;
drop table if exists t_x2p;
create table t_x2p (a int, b int, primary key (a, b));
create table t_x2c (a int, b int, w int, foreign key (a, b) references t_x2p (a, b), primary key (a, b));
insert into t_x2p values (1, 1);
insert into t_x2c values (1, 1, 5);
delete from t_x2c where a = 1;
drop table t_x1;
drop table t_x2c;
drop table t_x2p;
