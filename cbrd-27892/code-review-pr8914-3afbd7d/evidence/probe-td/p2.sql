update t set id = 9, b = bit_to_blob(X'CC') where id in (1,2);
commit;
