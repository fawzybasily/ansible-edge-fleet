# Edge fleet automation with Ansible

[![ansible-ci](https://github.com/fawzybasily/ansible-edge-fleet/actions/workflows/ansible-ci.yml/badge.svg)](https://github.com/fawzybasily/ansible-edge-fleet/actions/workflows/ansible-ci.yml)

> Portfolio sample. Everything here is fictional: **Acme Plastics GmbH** with
> two plants, `site-north` and `site-south`. It shows, in a small runnable form,
> the patterns I use to run Linux edge devices on a factory floor.
>
> Part of my platform portfolio:
> **ansible-edge-fleet** ·
> [gitops-platform-argocd](https://github.com/fawzybasily/gitops-platform-argocd) ·
> [netbox-network-as-code](https://github.com/fawzybasily/netbox-network-as-code)

## Problem

A manufacturer runs small Linux devices on the shop floor: **sensor gateways**,
**line displays** and **barcode scanners**, spread over two sites. Before this
project they were set up by hand:

- every device was slightly different (users, SSH settings, log limits),
- updating the on-device software meant SSH-ing into each box,
- OS patches either never happened or broke production at 10 a.m.,
- the shared admin key was never rotated, because nobody knew where it was installed.

## Architecture

```mermaid
flowchart LR
  subgraph git["Git repository"]
    inv["inventories/<br/>lab · production"]
    pb["playbooks/<br/>site · rolling_update · patch<br/>bootstrap_new_device · rotate_ssh_keys"]
    roles["roles/<br/>common · app_deploy · patching"]
    vault["group_vars/all/vault.yml<br/>(Ansible Vault)"]
  end

  ci["GitHub Actions<br/>yamllint · ansible-lint<br/>Molecule (common)"]
  ctl["Ansible controller<br/>svc-ansible key"]
  repo["Artifact repository<br/>edge-agent-x.y.z.tar.gz + .sha256"]

  subgraph north["site-north · 10.50.1.0/24"]
    n1["edge-n-01<br/>sensor-gateway"]
    n2["edge-n-02<br/>display"]
    n3["edge-n-03<br/>scanner"]
  end
  subgraph south["site-south · 10.50.2.0/24"]
    s1["edge-s-01<br/>sensor-gateway"]
    s2["edge-s-02<br/>display"]
    s3["edge-s-03<br/>scanner"]
  end

  git -- push / PR --> ci
  git -- checkout --> ctl
  ctl -- SSH --> north
  ctl -- SSH --> south
  north -- HTTP get_url + checksum --> repo
  south -- HTTP get_url + checksum --> repo
```

### Inventory: two independent axes

Every device belongs to one **site** group and one **role** group, so playbooks
can target any slice:

| | `role_sensor_gateway` | `role_display` | `role_scanner` |
|---|---|---|---|
| `site_north` | edge-n-01 | edge-n-02 | edge-n-03 |
| `site_south` | edge-s-01 | edge-s-02 | edge-s-03 |

```bash
ansible-playbook playbooks/site.yml --limit 'site_south:&role_display'
```

Variable layering, from weakest to strongest:

1. `roles/*/defaults/main.yml`: safe defaults.
2. `playbooks/group_vars/`: environment-independent values (`role_*.yml` sets the agent mode per device role).
3. `inventories/<env>/group_vars/`: per-environment and per-site values (`site_south` opens its patch window later).
4. `inventories/<env>/host_vars/`: one-off overrides (e.g. `edge-n-02` display refresh).
5. `group_vars/all/vault.yml`: secrets, encrypted with Ansible Vault.

### Roles

| Role | What it does | Safety nets |
|---|---|---|
| `common` | packages, time zone/NTP, admin group + users + keys, service user, journald limits, SSH hardening drop-in | `visudo -cf` and `sshd -t` validate before write. **Lock-out guard:** password auth is only disabled once `svc-ansible` has a key |
| `app_deploy` | downloads `edge-agent-<ver>.tar.gz`, verifies SHA-256, unpacks to `releases/<ver>/`, atomically switches `current`, renders env file + systemd unit, checks `/health` reports the new version, keeps the last 3 releases | immutable releases, checksum, `no_log` on the secret-bearing env file, health check gates the batch |
| `patching` | `apt` upgrade (safe or dist), autoremove, reboot if `/var/run/reboot-required` | runs only **inside the maintenance window** (days + `HH:MM`, windows may cross midnight). **Skips hosts with running containers.** `patching_force=true` for emergencies |

### Playbooks

| Playbook | Purpose |
|---|---|
| `site.yml` | Converge everything: `common` on all devices, `app_deploy` on all role groups |
| `rolling_update.yml` | New app version in batches `[1, 2, 100%]` with `max_fail_percentage: 25`. `block/rescue` rolls a failed host back to its previous release |
| `patch.yml` | Runs the `patching` role in batches of 34%, stops on the first failure |
| `bootstrap_new_device.yml` | First contact with a factory device: password login (from Vault) creates `svc-ansible`, its key and validated sudoers. A second play then proves key login + passwordless sudo |
| `rotate_ssh_keys.yml` | New key, then add it, log in with it (no ControlMaster reuse), make it exclusive, swap the files on the controller. `max_fail_percentage: 0` keeps the old key valid if anything fails |

## How to run

Requirements: Docker with Compose v2 and internet access (the devices install
Debian packages). Nothing else on the laptop: Ansible runs inside the
`controller` container.

```bash
docker compose up -d --build          # 6 edge devices + controller + artifact server
docker compose exec controller ansible-playbook playbooks/bootstrap_new_device.yml
docker compose exec controller ansible-playbook playbooks/site.yml
docker compose exec controller ansible-playbook playbooks/rolling_update.yml -e app_deploy_version=1.1.0
docker compose exec controller ansible-playbook playbooks/patch.yml
docker compose exec controller ansible-playbook playbooks/rotate_ssh_keys.yml
docker compose down -v                # clean up
```

Or run the whole story at once: `sh scripts/lab-demo.sh`.

### Things to try

- **Failed rollout and rollback:** `-e app_deploy_version=1.2.0`. That version
  crashes in `display` mode. The canary (`edge-n-01`, gateway) passes, batch 2
  (`edge-n-02`, `edge-n-03`) hits the broken display, which rolls back to its
  previous release. 1 of 2 failed is over 25%, so the rollout stops and site-south
  is never touched.
- **Maintenance window:** `patch.yml -e patching_force=false -e patching_window_start=03:00 -e patching_window_end=04:00`.
  Every host prints `SKIP … outside the window`.
- **Container guard:** `edge-s-03` has a fake `docker` binary that reports one
  running container (lab only, see `docker-compose.yml`). It is always skipped by `patch.yml`.
- **Lock-out guard:** run `site.yml` *before* bootstrap. `common` keeps password
  auth on and says why.

### Vault

`inventories/*/group_vars/all/vault.yml` are real Ansible Vault files encrypted
with the **public dummy password `acme-demo-vault-password`**. The controller
container writes it to `/root/.vault_pass` (outside the repo). On a native Linux
controller:

```bash
printf 'acme-demo-vault-password\n' > .vault_pass && chmod 600 .vault_pass   # git-ignored
export ANSIBLE_VAULT_PASSWORD_FILE=$PWD/.vault_pass
ansible-vault view inventories/lab/group_vars/all/vault.yml
```

All secret values inside are `CHANGE_ME` placeholders.

### CI (`.github/workflows/ansible-ci.yml`)

The same pipeline design runs on Bitbucket Pipelines or GitLab CI; here it is GitHub Actions:

1. **lint:** `yamllint --strict`, `ansible-lint` (production profile), `--syntax-check` of every playbook.
2. **molecule** (after lint passes): builds a Debian 12 + systemd container, runs `common`, checks
   **idempotence** and verifies the result (`sshd -T`, group membership, `visudo -c`, time zone).

Running playbooks against devices is deliberately **not** part of CI. Rollouts stay
a manual, reviewed step.

### Repository layout

```
├── ansible.cfg · requirements.{txt,yml} · .yamllint · .ansible-lint
├── docker-compose.yml               lab: 6 devices, controller, artifact server
├── inventories/{lab,production}/    hosts.yml, group_vars (incl. vault), host_vars
├── playbooks/                       5 playbooks + environment-independent group_vars
├── roles/{common,app_deploy,patching}/   common has a Molecule scenario
├── lab/                             Dockerfiles + helper scripts for the lab
├── sample-data/artifacts/src/       edge-agent 1.0.0 / 1.1.0 / 1.2.0 (broken)
└── .github/workflows/ansible-ci.yml
```

## What this shows

- **Inventory design** that scales across sites and device types without duplication.
- **Idempotent, layered roles** with validated config writes (`visudo`, `sshd -t`).
- **Safe change patterns for production:** lock-out guard, canary + batches,
  `max_fail_percentage`, automatic rollback, maintenance windows, workload-aware patching.
- **Release engineering on the edge:** immutable versioned releases, checksums,
  atomic symlink switch, health-gated rollout, systemd sandboxing.
- **Secrets hygiene:** Ansible Vault, `no_log`, git-ignored password files, key rotation without lock-out.
- **Testing and CI:** yamllint + ansible-lint (production profile), Molecule with idempotence check,
  a full Docker lab that needs no company network.

### Lab limitations

- Containers run `privileged` with the host cgroup so that systemd works. Fine on a laptop, but never use this setup in production.
- Containers cannot reboot or set the clock, so the lab inventory sets `patching_allow_reboot: false`
  and `common_manage_ntp: false`.
