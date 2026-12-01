#!/usr/bin/env bash
# CBRD-28550: unload t_oos_fetch from oosbench in client-server mode (xlocator_fetch_all path).
# usage: unload.sh <outdir>
set -euo pipefail
out=${1:?outdir}
rm -rf "${out:?}"
mkdir -p "$out"
echo "t_oos_fetch" > "$out/classes.txt"
cubrid unloaddb -C -d -i "$out/classes.txt" --input-class-only -O "$out" oosbench
md5sum "$out/oosbench_objects"
