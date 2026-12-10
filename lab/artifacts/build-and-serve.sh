#!/bin/sh
# Packs every sample-data/artifacts/src/<app>-<version>/ directory into
# <app>-<version>.tar.gz + .sha256 and serves them over HTTP on :8000.
# This stands in for the real artifact repository.
set -eu
mkdir -p /srv/dist
for dir in /src/*/; do
  name=$(basename "$dir")
  # Stage a copy with sane permissions: a bind mount from Windows shows every
  # file as 0777, which must never end up on a device.
  rm -rf "/tmp/stage/${name}" && mkdir -p "/tmp/stage/${name}"
  cp -R "$dir". "/tmp/stage/${name}/"
  find "/tmp/stage/${name}" -type d -exec chmod 0755 {} +
  find "/tmp/stage/${name}" -type f -exec chmod 0644 {} +
  # Archive the CONTENTS (no "./" entry) so unpacking never changes the
  # permissions of the release directory itself.
  (cd "/tmp/stage/${name}" && tar -czf "/srv/dist/${name}.tar.gz" $(ls -A))
  (cd /srv/dist && sha256sum "${name}.tar.gz" | cut -d' ' -f1 > "${name}.tar.gz.sha256")
  echo "built ${name}.tar.gz"
done
cd /srv/dist && exec python3 -m http.server 8000
