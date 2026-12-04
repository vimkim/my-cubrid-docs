drop table if exists t_odku;
create table t_odku (id int primary key, k int, c1 bit varying, c2 bit varying) partition by range (id) (partition p0 values less than (10), partition p1 values less than maxvalue);
insert into t_odku values (1,0,CAST(REPEAT(X'A1',6000) AS BIT VARYING),CAST(REPEAT(X'B2',6000) AS BIT VARYING));
insert into t_odku values (1,5,NULL,NULL) on duplicate key update k = k + 5;
select 'odku-stay', id, k, c1=CAST(REPEAT(X'A1',6000) AS BIT VARYING), c2=CAST(REPEAT(X'B2',6000) AS BIT VARYING) from t_odku;
insert into t_odku values (1,5,NULL,NULL) on duplicate key update id = 11;
select 'odku-move', id, k, c1=CAST(REPEAT(X'A1',6000) AS BIT VARYING), c2=CAST(REPEAT(X'B2',6000) AS BIT VARYING) from t_odku;
