#!/usr/bin/env bash
# usage: verify-node.sh N  -> prints verification output for node N (stderr dropped: debug build logs there)
podman exec "cbrd28536-ha$1" bash -c ". /env.sh && csql -u dba hadb@localhost -i /poc/verify.sql 2>/dev/null" | grep -v -E '^$|sec\)|^Time:'
