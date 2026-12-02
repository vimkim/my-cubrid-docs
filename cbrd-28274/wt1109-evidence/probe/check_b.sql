select id, length(v), substr(v, 16999, 2), w from t order by id;
select count(*), sum(id) from t;
