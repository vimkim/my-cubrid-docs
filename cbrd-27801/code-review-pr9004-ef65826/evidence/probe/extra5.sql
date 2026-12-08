-- multi-chunk OOS values (> one page): the boundary item RVREPL_DUMMY_OOS_RECORD must also carry the key
create table t_big (id int, k int, v bit varying, constraint pk_big primary key (id, k));
insert into t_big values (1, 1, cast(repeat('ab', 20000) as bit varying));
update t_big set v = cast(repeat('cd', 20000) as bit varying) where id = 1;
select id, k, octet_length(v) from t_big;
-- DESC key column and a varchar key column in a composite PK
create table t_desc (id int, s varchar(20), v bit varying, constraint pk_desc primary key (id desc, s));
insert into t_desc values (7, 'abc', cast(repeat('ab', 5000) as bit varying));
update t_desc set v = cast(repeat('cd', 5000) as bit varying) where id = 7;
select id, s, octet_length(v) from t_desc;
