#!/usr/bin/env bash
set -euxo pipefail

cp -a /ctx/system_files/. /

mapfile -t packages < <(grep -vE '^[[:space:]]*(#|$)' /ctx/build_files/packages.txt)
dnf -y install "${packages[@]}"

# NetBird's %post runs "netbird service install/start", which needs a running
# systemd and fails in a container build. Skip scriptlets and ship our own unit.
# The optional netbird-selinux policy also depends on its scriptlet, so leave it
# out: the daemon then runs unconfined, as it does on hosts without that package.
dnf -y --enable-repo=netbird --setopt=tsflags=noscripts \
    --setopt=install_weak_deps=False install netbird

# Presets cover first boot; this sets the same state in the image itself.
enabled=(docker.service netbird.service netbird-join.service arcane.service
    cockpit.service podman.socket brew-setup.service brew-update.timer
    brew-upgrade.timer homelab-brew.service
    homelab-expire-default-password.service sshd.service
    homelab-update-reboot.timer)
systemctl preset "${enabled[@]}" tailscaled.service

# Fail the build if a piece this server depends on is missing.
for unit in "${enabled[@]}"; do
    systemctl is-enabled "${unit}"
done
netbird version
docker --version
docker compose version
test -s /usr/share/homebrew.tar.zst
ssh-keygen -q -t ed25519 -N '' -f /tmp/hostkey
sshd -T -h /tmp/hostkey > /tmp/sshd-settings
grep -xi 'permitrootlogin no' /tmp/sshd-settings
grep -xi 'passwordauthentication yes' /tmp/sshd-settings
getent shadow root | grep -E '^root:[!*]'
rpm -q cockpit-files cockpit-machines cockpit-networkmanager cockpit-ostree \
    cockpit-podman cockpit-selinux cockpit-sosreport cockpit-storaged cockpit-system

dnf clean all
rm -rf /var/lib/dnf /var/log/dnf5.log* /run/dnf
