UPDATE tu SET x = x + 10;
COMMIT;
SELECT id, x, y FROM tu ORDER BY id;
