create table f (a int, b varchar(100));
insert into f select rownum, md5(to_char(rownum)) || md5(to_char(rownum + 7)) from db_class a, db_class b, db_class c limit 100000;
commit;
delete from f;
commit;
