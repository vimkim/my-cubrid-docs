update t set a = 'u' || id where id <= 2;
delete from t where id = 5;
commit;
select id, a, length(d) from t order by id;
