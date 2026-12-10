#!/bin/sh
# Walks through the whole story against the Docker lab. Run from the repo root:
#   sh scripts/lab-demo.sh
set -eu
run() { echo; echo ">>> $*"; docker compose exec -T controller "$@"; }

docker compose up -d --build

run ansible-playbook playbooks/bootstrap_new_device.yml          # factory -> svc-ansible + key
run ansible-playbook playbooks/site.yml                          # baseline + edge-agent 1.0.0
run ansible-playbook playbooks/rolling_update.yml -e app_deploy_version=1.1.0
run ansible-playbook playbooks/patch.yml                         # edge-s-03 is skipped (container running)

echo; echo ">>> rolling_update to the BROKEN 1.2.0 - expected to stop after batch 2 and roll back"
docker compose exec -T controller ansible-playbook playbooks/rolling_update.yml -e app_deploy_version=1.2.0 || true
run ansible edge -m ansible.builtin.uri -a "url=http://127.0.0.1:8080/health" -o

run ansible-playbook playbooks/rotate_ssh_keys.yml
run ansible edge -m ansible.builtin.ping
