// Probe: call the production repl_key_unpack_log (libcubridsa.so at head 5897202a99cb) on payloads
// laid out like the pre-#7374 writer (no RK digest; length not trimmed) and the current writer.
#include <cstdio>
#include <cstring>
#include <arpa/inet.h>
bool repl_key_unpack_log (const char *data, int length, const char **class_name, const char **key,
                          int *key_length, const char **metadata, int *metadata_length);
static int put_int (char *p, int v) { int n = htonl (v); memcpy (p, &n, 4); return 4; }
// layout: [key_len][name_len(padded)][name padded to 4][pad to 8][key bytes][pad to 4][tail...]
static int build (char *buf, const char *name, int key_len, int tail_kind, int extra_tail)
{
  memset (buf, 0, 256);
  int off = 0;
  off += put_int (buf + off, key_len);
  int nl = (int) strlen (name) + 1, padded = (nl + 3) & ~3;
  off += put_int (buf + off, padded);
  memcpy (buf + off, name, nl); off += padded;
  off = (off + 7) & ~7;                       /* or_pack_mem_value aligns to 8 */
  memset (buf + off, 0x5a, key_len); off += key_len;
  off = (off + 3) & ~3;
  if (tail_kind == 1) { off += put_int (buf + off, 8); memset (buf + off, 0x11, 8); off += 8; } /* current: digest */
  off += extra_tail;                           /* old writer: unused zero bytes of the size estimate */
  return off;
}
static void run (const char *label, const char *name, int key_len, int tail_kind, int extra_tail)
{
  char buf[256]; const char *cn = 0, *k = 0, *m = 0; int kl = 0, ml = -1;
  int len = build (buf, name, key_len, tail_kind, extra_tail);
  bool ok = repl_key_unpack_log (buf, len, &cn, &k, &kl, &m, &ml);
  printf ("%-58s len=%3d -> %s", label, len, ok ? "true " : "false");
  if (ok) printf (" class=%s key_off=%ld key_len=%d metadata=%s len=%d", cn, (long) (k - buf), kl, m ? "present" : "NULL", ml);
  printf ("\n");
}
int main ()
{
  /* INT key: domain 4 + value 4 + or_pack_mem_value header -> use 12 written bytes as the reviewer computed */
  run ("current writer, dba.t, digest", "dba.t", 12, 1, 0);
  run ("current writer, dba.tbl_with_a_longer_name, digest", "dba.tbl_with_a_longer_name", 12, 1, 0);
  run ("pre-#7374 trimmed (hypothetical), dba.t", "dba.t", 12, 0, 0);
  run ("pre-#7374 untrimmed, dba.t (4 zero tail bytes)", "dba.t", 12, 0, 4);
  run ("pre-#7374 untrimmed, dba.cp__p__p1 (4 zero tail bytes)", "dba.cp__p__p1", 12, 0, 4);
  run ("pre-#7374 untrimmed, dba.tbl_with_a_longer_name (0 tail)", "dba.tbl_with_a_longer_name", 12, 0, 0);
  return 0;
}
