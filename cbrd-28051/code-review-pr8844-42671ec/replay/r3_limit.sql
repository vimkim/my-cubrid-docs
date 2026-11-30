CREATE TABLE t_ok (id INT, b BIT(129568));
INSERT INTO t_ok VALUES (1, B'1');
UPDATE t_ok SET id = 3 WHERE id = 1;
UPDATE t_ok SET id = 4 WHERE id = 3;
COMMIT;
DELETE FROM t_ok WHERE id = 4;
COMMIT;
CREATE TABLE t_ok2 (id INT, b BIT(129576));
CREATE TABLE t_ov (id INT, b BIT(129536), v VARCHAR(10));
INSERT INTO t_ov (id) VALUES (1);
UPDATE t_ov SET id = 2;
COMMIT;
-- F5 clause order
CREATE TABLE t_ord (id INT, y BIT(100000));
ALTER TABLE t_ord ADD COLUMN x BIT(100000), DROP COLUMN y;
ALTER TABLE t_ord DROP COLUMN y, ADD COLUMN x BIT(100000);
SELECT attr_name FROM db_attribute WHERE class_name='t_ord' ORDER BY def_order;
