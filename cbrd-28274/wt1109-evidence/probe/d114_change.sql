alter table t change v v bigint;
commit;
select id, v from t order by id;
