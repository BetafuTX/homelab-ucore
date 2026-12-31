#!/usr/bin/env bash
# Install the ISO into a throwaway VM, boot it, sign in as admin/admin, change
# the password and check the services. Needs KVM, QEMU, Podman and Python 3.
#   scripts/test-iso.sh path/to/ready-homelab-ucore-live-iso.x86_64.iso
set -euo pipefail

iso="$(realpath "${1:?usage: test-iso.sh ISO}")"
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${PWD}/vm-test.XXXXXX")"
trap 'kill "$(cat "${work}/pid" 2>/dev/null)" 2>/dev/null || true' EXIT

podman run --rm -i quay.io/coreos/butane:release --strict \
    < "${root}/config/homelab.bu" > "${work}/homelab.ign"
printf '#!/bin/bash\nsystemctl poweroff\n' > "${work}/off.sh"
# Same ISO, but installing by itself so that no one has to type.
podman run --rm -v "${work}:/work" -v "$(dirname "${iso}"):/iso:ro" \
    quay.io/coreos/coreos-installer:release iso customize --force \
    --dest-device /dev/vda --dest-ignition /work/homelab.ign \
    --dest-console ttyS0 --live-karg-append console=ttyS0 \
    --post-install /work/off.sh -o /work/auto.iso "/iso/$(basename "${iso}")"

qemu-img create -q -f qcow2 "${work}/disk.qcow2" 40G
vm=(qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 8192 -display none
    -drive "file=${work}/disk.qcow2,if=virtio")

echo "== Installing"
timeout 900 "${vm[@]}" -serial "file:${work}/install.log" -cdrom "${work}/auto.iso" -boot d ||
    { tail -60 "${work}/install.log"; exit 1; }
rm -f "${work}/auto.iso"

echo "== First boot"
"${vm[@]}" -serial "file:${work}/boot.log" -pidfile "${work}/pid" -daemonize \
    -nic user,model=virtio,hostfwd=tcp:127.0.0.1:2222-:22
python3 "${root}/scripts/vm-login-check.py" || { tail -80 "${work}/boot.log"; exit 1; }
