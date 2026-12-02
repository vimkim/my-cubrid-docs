-- 11. --no-auto-commit: a rejected ALTER rolls back only to its savepoint
create table t_sub (id int, v int, content bit varying storage force_inline);
insert into t_sub values (1, 0, cast (repeat ('AA', 16100) as bit varying));
create table t_sup (pad bit(1600));
commit;
insert into t_sub (id, v) values (2, 0);
alter table t_sub add superclass t_sup;
select 'T11_ROWS_BEFORE_COMMIT', count(*) from t_sub;
select 'T11_SUPERS', count(*) from db_direct_super_class where class_name = 't_sub';
update t_sub set v = v + 1 where id = 1;
commit;
select 'T11_ROWS_AFTER_COMMIT', count(*) from t_sub;
select 'T11_V', id, v from t_sub order by 2;
alter table t_sub add superclass t_sup;
rollback;
select 'T11_SUPERS_END', count(*) from db_direct_super_class where class_name = 't_sub';
