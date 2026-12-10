#!/bin/sh
# Prepares the lab controller on every start (idempotent):
#   * SSH keys for svc-ansible, alice and bob   -> named volume, not the repo
#   * the DUMMY vault password                   -> outside the bind mount
# Both live outside /work on purpose: a Windows bind mount shows every file as
# 0777, which makes ssh reject private keys and Ansible try to EXECUTE the
# vault password file.
set -eu

KEYDIR=/root/.ssh/acme
mkdir -p "$KEYDIR" && chmod 700 /root/.ssh "$KEYDIR"
for name in svc-ansible alice bob; do
  [ -f "$KEYDIR/${name}_ed25519" ] || \
    ssh-keygen -q -t ed25519 -N '' -C "${name}@lab.test" -f "$KEYDIR/${name}_ed25519"
done
cp -f "$KEYDIR/alice_ed25519.pub" "$KEYDIR/alice.pub"
cp -f "$KEYDIR/bob_ed25519.pub"   "$KEYDIR/bob.pub"

# DUMMY password for the sample vault files. Public on purpose - never reuse.
[ -f /root/.vault_pass ] || { printf '%s\n' 'acme-demo-vault-password' > /root/.vault_pass; chmod 600 /root/.vault_pass; }

exec "$@"
