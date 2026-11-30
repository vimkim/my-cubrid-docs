# Arithmetic model of heap_recdes_read_var_offsets() bound predicate (heap_file.c:11780-11800),
# copied expression: reject iff length < 8 or table_bytes < 0 or location < 0
#                     or location > table_bytes / offset_size - 2   (pair read)
# Question: can a well-formed record (VOT of n_var+1 entries, aligned to 4, fully inside the record) be rejected
# for any variable attribute location in [0, n_var-1]?  Minimum record = header + aligned VOT (no data).
def align(x, a=4): return (x + a - 1) // a * a
def rejects(length, header, offset_size, location):
    table_bytes = length - header
    return (length < 8 or table_bytes < 0 or location < 0
            or location > table_bytes // offset_size - 2)
false_rejects = 0; checked = 0
for offset_size in (1, 2, 4):
    for header in (8, 16, 24, 32, 40):
        for n_var in range(1, 160):
            vot = align((n_var + 1) * offset_size)
            for extra in (0, 24, 100):
                length = header + vot + extra
                for loc in range(n_var):
                    checked += 1
                    if rejects(length, header, offset_size, loc):
                        false_rejects += 1
                        print("FALSE REJECT", offset_size, header, n_var, extra, loc)
                # also: location == n_var (one past) must be rejected only when VOT is minimal
print("checked", checked, "false_rejects", false_rejects)
# the three truncation lengths used by the PR's unit tests (non-MVCC header 8, 2-byte VOT, location 0)
for length in (8 + 2, 8, 4):
    print("truncated length", length, "rejected", rejects(length, 8, 2, 0))
# older-layout record (fewer VOT entries) probed with a larger location: when is it still accepted (reads garbage in-record)?
for offset_size, vot_entries_n in ((2, 2), (4, 2), (1, 2)):
    n_var_rec = 1
    length = 8 + align((n_var_rec + 1) * offset_size) + 24
    first_rejected = next(l for l in range(1000) if rejects(length, 8, offset_size, l))
    print("older-layout 1-var OOS record, offset_size", offset_size, "length", length, "first location rejected", first_rejected)
