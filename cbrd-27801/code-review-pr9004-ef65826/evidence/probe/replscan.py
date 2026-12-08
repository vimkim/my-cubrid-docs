#!/usr/bin/env python3
"""Scan a CUBRID active log file for LOG_REPLICATION_DATA payloads of the given class names.

Payload layout written by repl_log_insert_internal (src/transaction/replication.c):
  int packed_key_len ; int class_name_padded_len ; class_name[padded] ; pad to 8 ;
  key bytes (packed_key_len) ; pad to 4 ; int metadata_len ; metadata
preceded by LOG_REC_REPLICATION { LOG_LSA lsa(8); int length; int rcvindex }.
"""
import re, struct, sys

RCV = {98: "RVREPL_DATA_INSERT", 99: "RVREPL_DATA_UPDATE", 100: "RVREPL_DATA_DELETE", 101: "RVREPL_STATEMENT",
       102: "RVREPL_DATA_UPDATE_START", 103: "RVREPL_DATA_UPDATE_END", 139: "RVREPL_OOS_INSERT",
       141: "RVREPL_DUMMY_OOS_RECORD", 144: "RVREPL_OOS_REUSE"}

def al(x, a):
    return (x + a - 1) // a * a

def main():
    path = sys.argv[1]
    classes = [c.encode() for c in sys.argv[2:]]
    data = open(path, "rb").read()
    found = []
    for cn in classes:
        pat = re.compile(re.escape(cn) + b"\x00")
        for m in pat.finditer(data):
            p = m.start()
            if p < 24:
                continue
            lpad = struct.unpack_from(">i", data, p - 4)[0]
            if lpad != al(len(cn) + 1, 4):
                continue
            n = struct.unpack_from(">i", data, p - 8)[0]
            ps = p - 8
            rcv = struct.unpack_from("<i", data, ps - 4)[0]
            ln = struct.unpack_from("<i", data, ps - 8)[0]
            if rcv not in RCV:
                # try one 4-byte pad variant
                continue
            ks = ps + al(8 + lpad, 8)
            key = data[ks:ks + max(n, 0)]
            found.append((ps, RCV[rcv], cn.decode(), ln, n, key))
    found.sort()
    for ps, rcv, cn, ln, n, key in found:
        print("off=%d %-24s class=%s payload_len=%d packed_key_len=%d key_hex=%s" % (ps, rcv, cn, ln, n, key[:48].hex()))
    print("TOTAL records found: %d" % len(found))

main()
