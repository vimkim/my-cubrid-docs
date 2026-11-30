-- R2-R1: check fires for FORCE_INLINE row
CREATE TABLE t_fi (id INT, a BIT VARYING STORAGE FORCE_INLINE);
INSERT INTO t_fi VALUES (1, CAST(REPEAT('AA', 12000) AS BIT VARYING));
COMMIT;
ALTER TABLE t_fi ADD COLUMN b BIT(48000);
SELECT COUNT(*) FROM db_attribute WHERE class_name='t_fi' AND attr_name='b';
UPDATE t_fi SET id = 2;
COMMIT;
-- R2-R4: rejection via subclass then reuse
CREATE TABLE p2 (id INT);
CREATE TABLE c2 UNDER p2 (f BIT(100000));
ALTER TABLE p2 ADD COLUMN g BIT(60000);
ALTER TABLE p2 ADD COLUMN h INT;
INSERT INTO c2 (id) VALUES (1);
SELECT attr_name FROM db_attribute WHERE class_name='c2' ORDER BY def_order;
COMMIT;
-- F2 probe: size of (a BIT(129600), v VARCHAR(100)) minimal record
CREATE TABLE probe (a BIT(129600), v VARCHAR(100));
