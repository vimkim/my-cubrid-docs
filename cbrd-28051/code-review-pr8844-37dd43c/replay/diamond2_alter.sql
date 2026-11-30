ALTER TABLE g_a ADD COLUMN z BIGINT;
SELECT class_name, attr_name FROM db_attribute WHERE class_name LIKE 'g\_%' ESCAPE '\' AND attr_name='z';
SELECT COUNT(*) FROM g_d;
UPDATE g_d SET k = k;
DELETE FROM g_d WHERE k >= 16170;
ALTER TABLE g_a ADD COLUMN z BIGINT;
SELECT class_name FROM db_attribute WHERE attr_name='z' AND class_name LIKE 'g%' ORDER BY 1;
