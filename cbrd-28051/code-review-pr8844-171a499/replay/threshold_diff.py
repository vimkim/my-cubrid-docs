# Differential probe: ALTER ADD COLUMN accept boundary vs INSERT accept boundary, same row,
# for a FORCE_INLINE column plus an OOS-eligible column. Usage: python3 -I threshold_diff.py <prefix> > out.sql
import os, sys
p = sys.argv[1]
f = os.urandom(16000).hex()
v = os.urandom(2000).hex()
ks = [200, 160, 140, 128, 120, 112, 104, 96, 88, 80, 72, 64, 56, 48, 40, 32, 24, 16, 8]
# twin tables: c declared at CREATE, same row inserted
for k in ks:
    print("CREATE TABLE %s_tw%d (id INT, f BIT VARYING STORAGE FORCE_INLINE, v BIT VARYING, c BIT(%d));" % (p, k, 8 * k))
    print("INSERT INTO %s_tw%d (id, f, v) VALUES (%d, X'%s', X'%s');" % (p, k, k, f, v))
print("CREATE TABLE %s_alt (id INT, f BIT VARYING STORAGE FORCE_INLINE, v BIT VARYING);" % p)
print("INSERT INTO %s_alt (id, f, v) VALUES (1, X'%s', X'%s');" % (p, f, v))
for k in ks:
    print("ALTER TABLE %s_alt ADD COLUMN c BIT(%d);" % (p, 8 * k))
print("SELECT 'ALTER_ACCEPTED_PREC', prec FROM db_attribute WHERE class_name='%s_alt' AND attr_name='c';" % p)
print("UPDATE %s_alt SET id = id + 1;" % p)
print("SELECT 'TWIN_ACCEPTED', class_name FROM db_class WHERE class_name LIKE '%s\\_tw%%' ESCAPE '\\' AND class_name IN (SELECT class_name FROM db_class) ORDER BY 2;" % p)
for k in ks:
    print("SELECT '%s_tw%d', COUNT(*) FROM %s_tw%d;" % (p, k, p, k))
