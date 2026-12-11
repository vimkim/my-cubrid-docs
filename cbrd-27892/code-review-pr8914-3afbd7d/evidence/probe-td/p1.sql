create table t(id int primary key, b blob);
insert into t values (1, bit_to_blob(X'AA')), (2, bit_to_blob(X'BB'));
commit;
select id, blob_to_bit(b) from t order by id;
