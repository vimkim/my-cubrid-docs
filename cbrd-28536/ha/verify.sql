select name, current_val, increment_val, started, cyclic, cached_num, length(comment), md5(comment) from db_serial order by name;
select count(*), max(id), md5(group_concat(lpad(to_char(id),5,'0') || v order by 1 separator ',')) from t;
select vclass_name, length(vclass_def), md5(vclass_def) from db_vclass where vclass_name = 'v_big';
select name, length(action_definition), md5(action_definition) from _db_trigger order by name;
select count(*), md5(group_concat(lpad(to_char(def_order),4,'0') || attr_name || ':' || ifnull(comment,'') order by 1 separator ',')) from db_attribute where class_name = 'wide';
select count(*) from db_partition where class_name = 'pt';
