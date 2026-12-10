# Fake edge device: Debian 12 + systemd (PID 1) + OpenSSH.
# It starts "factory fresh": only the `setup` account with a password, exactly
# what bootstrap_new_device.yml expects on real hardware.
FROM debian:12

ARG FACTORY_PASSWORD=CHANGE_ME
ENV container=docker DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      systemd systemd-sysv dbus openssh-server sudo python3 python3-apt \
      ca-certificates iproute2 procps tzdata \
 && apt-get clean && rm -rf /var/lib/apt/lists/* \
 # trim units that make no sense in a container
 && rm -f /lib/systemd/system/multi-user.target.wants/getty* \
          /etc/systemd/system/getty.target.wants/* \
 # every container gets its OWN host keys on first boot (see unit below)
 && rm -f /etc/ssh/ssh_host_* \
 && useradd --create-home --shell /bin/bash --groups sudo setup \
 && echo "setup:${FACTORY_PASSWORD}" | chpasswd

COPY ssh-hostkeys.service /etc/systemd/system/ssh-hostkeys.service
RUN systemctl enable ssh-hostkeys.service ssh.service

STOPSIGNAL SIGRTMIN+3
CMD ["/sbin/init"]
