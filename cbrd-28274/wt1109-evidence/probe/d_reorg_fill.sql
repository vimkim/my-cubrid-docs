alter table t reorganize partition p0 into (partition q0 values less than (3), partition q1 values less than (100));
commit;
create table g (a int, b varchar(100));
insert into g select rownum, md5(to_char(rownum)) || md5(to_char(rownum + 7)) from db_class a, db_class b, db_class c limit 100000;
commit;
delete from g;
commit;
