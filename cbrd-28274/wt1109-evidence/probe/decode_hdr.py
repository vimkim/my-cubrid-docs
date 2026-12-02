# Decode the MVCC header of heap slots straight from a stopped database volume (release build has no gdb symbols).
# Usage: python3 -I decode_hdr.py VOLUME PAGEID:OFFSET[,OFFSET...] ...  (16 KiB I/O page, 32 B FILEIO header)
import struct, sys
vol = sys.argv[1]
with open(vol, "rb") as f:
    for spec in sys.argv[2:]:
        pid, offs = spec.split(":")
        f.seek(int(pid) * 16384 + 32); page = f.read(16344)
        for o in map(int, offs.split(",")):
            r = page[o:o + 40]; rf = struct.unpack(">I", r[:4])[0]; fl = (rf >> 24) & 0x1f; off = 8; ins = dl = None
            if fl & 1: ins = struct.unpack(">Q", r[off:off + 8])[0]; off += 8
            if fl & 2: dl = struct.unpack(">Q", r[off:off + 8])[0]; off += 8
            print(f"page={pid} slot_offset={o} flags=0x{fl:02x} repid={rf & 0xffffff} insid={ins} delid={dl}" + (f" (0x{dl:x})" if dl else ""))
