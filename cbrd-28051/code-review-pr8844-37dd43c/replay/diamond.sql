-- diamond, FORCE_INLINE big row in d_d
CREATE TABLE d_a (k INT, v VARCHAR STORAGE FORCE_INLINE);
CREATE TABLE d_b UNDER d_a (b INT);
CREATE TABLE d_c UNDER d_a (c INT);
CREATE TABLE d_d UNDER d_b, d_c (d INT) INHERIT k OF d_b, v OF d_b;
INSERT INTO d_d (k, v) VALUES (1, REPEAT('x', 16100));
ALTER TABLE d_a ADD COLUMN z BIGINT;
SELECT attr_name FROM db_attribute WHERE class_name='d_d' ORDER BY 1;
UPDATE d_d SET v = REPEAT('x', 100);
ALTER TABLE d_a ADD COLUMN z BIGINT;
SELECT attr_name FROM db_attribute WHERE class_name='d_d' ORDER BY 1;

