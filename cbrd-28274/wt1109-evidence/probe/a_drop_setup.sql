create table t (id int, c1 char(2048), c2 char(2048), c3 char(2048), c4 char(2048), c5 char(2048), c6 char(2048), c7 char(2048), c8 char(2048), c9 char(2048), c10 char(2048), v varchar(10)) partition by range (id) (partition p0 values less than (100));
insert into t (id, c1, c2, c3, c4, c5, c6, c7, c8, c9, c10, v) select rownum, 'a','b','c','d','e','f','g','h','i','j', 'v' || rownum from db_class limit 5;
commit;
alter table t drop column c1, c2, c3, c4, c5, c6, c7, c8, c9, c10;
commit;
select id, v from t order by id;
