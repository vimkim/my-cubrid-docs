#!/usr/bin/env bash
# CBRD-28536 HA test: two podman containers (ha1 master, ha2 slave) running the POC debug install.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
INST=/home/vimkim/.cub/install/CBRD-28536-bigone-poc/debug_gcc
JDK=/home/vimkim/.local/share/mise/installs/java/temurin-8.0.462+8
NET=cbrd28536-ha
TOGGLE=${TOGGLE:-1}
PAGE=${PAGE:-4K}

podman network exists "$NET" || podman network create --subnet 10.89.36.0/24 "$NET"
for n in 1 2; do
  podman rm -f "cbrd28536-ha$n" >/dev/null 2>&1 || true
  rm -rf "${HERE:?}/node$n"
  mkdir -p "$HERE/node$n"
  cp -a "$INST" "$HERE/node$n/CUBRID"
  rm -rf "${HERE:?}/node$n/CUBRID/databases" "${HERE:?}/node$n/CUBRID/log" "${HERE:?}/node$n/CUBRID/var" "${HERE:?}/node$n/CUBRID/tmp"
  mkdir -p "$HERE/node$n/CUBRID/databases" "$HERE/node$n/CUBRID/log" "$HERE/node$n/CUBRID/var" "$HERE/node$n/CUBRID/tmp" "$HERE/node$n/poc"
  cat > "$HERE/node$n/CUBRID/conf/cubrid.conf" <<CONF
[service]
service=server

[common]
data_buffer_size=128M
log_buffer_size=16M
max_clients=50
cubrid_port_id=1523
db_volume_size=64M
log_volume_size=64M
log_max_archives=0
ha_mode=on
CONF
  cat > "$HERE/node$n/CUBRID/conf/cubrid_ha.conf" <<CONF
[common]
ha_port_id=59901
ha_node_list=hagrp@ha1:ha2
ha_db_list=hadb
ha_copy_sync_mode=sync:sync
ha_apply_max_mem_size=300
CONF
  cat > "$HERE/node$n/env.sh" <<ENVS
export CUBRID=$INST
export CUBRID_DATABASES=$INST/databases
export PATH=$INST/bin:$JDK/bin:/usr/bin:/usr/sbin:/bin
export LD_LIBRARY_PATH=$INST/lib
export JAVA_HOME=$JDK
export CUBRID_POC_SYSCLASS_OOS=$TOGGLE
export CUBRID_POC_SERIAL_INLINE=${SERIAL_INLINE:-0}
export CUBRID_POC_BIGONE_LOG=/poc/bigone.log
ENVS
  podman run -d --name "cbrd28536-ha$n" --hostname "ha$n" --network "$NET" --ip "10.89.36.1$n" \
    --add-host ha1:10.89.36.11 --add-host ha2:10.89.36.12 \
    --userns=keep-id --user 1000:1000 --shm-size=1g \
    -v "$HERE/node$n/CUBRID:$INST:Z" -v "$JDK:$JDK:ro" -v "$HERE/node$n/poc:/poc:Z" -v "$HERE/node$n/env.sh:/env.sh:ro,Z" \
    --entrypoint sleep localhost/cbrd27006-ha-node infinity
done
for n in 1 2; do
  podman exec "cbrd28536-ha$n" bash -c ". /env.sh && cd \$CUBRID_DATABASES && cubrid createdb --db-volume-size=64M --log-volume-size=64M --db-page-size=$PAGE --log-page-size=$PAGE hadb en_US.utf8"
done
