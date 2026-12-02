alter table t change v v bigint;
commit;
select id, v, a, length(d) from t order by id;
