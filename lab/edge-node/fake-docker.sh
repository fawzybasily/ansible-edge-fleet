#!/bin/sh
# LAB ONLY. Mounted as /usr/local/bin/docker on edge-s-03 to simulate a device
# that runs a container workload. `docker ps --quiet` prints one fake ID.
case "$*" in
  *ps*) echo "0123456789ab" ;;
  *)    echo "fake docker (lab): $*" >&2 ;;
esac
