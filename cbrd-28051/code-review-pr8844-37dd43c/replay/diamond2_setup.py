# Generates the random-data setup SQL used for the diamond ADD COLUMN replay (diamond2_setup.sql).
# Usage: python3 -I diamond2_setup.py > diamond2_setup.sql
import os
print('''CREATE TABLE g_a (k INT, v BIT VARYING STORAGE FORCE_INLINE);
CREATE TABLE g_b UNDER g_a (b INT);
CREATE TABLE g_c UNDER g_a (c INT);
CREATE TABLE g_d UNDER g_b, g_c (d INT) INHERIT k OF g_b, v OF g_b;''')
for n in (16200, 16190, 16180, 16175, 16170, 16165, 16160, 16150):
    print("INSERT INTO g_d (k, v) VALUES (%d, X'%s');" % (n, os.urandom(n).hex()))
print('SELECT MAX(k) FROM g_d;')
