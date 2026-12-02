select id, v, a, length(d), substr(d, 20999, 2) from t order by id;
select count(*), sum(id), sum(v) from t;
