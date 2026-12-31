#!/usr/bin/env bash
# Type the README's install steps in a throwaway VM, start the result, sign in
# as admin/admin, change the password and check the services. Needs KVM, QEMU,
# Podman and Python 3.
#   scripts/test-iso.sh path/to/ready-homelab-ucore-live-iso.x86_64.iso
set -euo pipefail

iso="$(realpath "${1:?usage: test-iso.sh ISO}")"
root="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d "${PWD}/vm-test.XXXXXX")"
trap 'kill "$(cat "${work}/pid" 2>/dev/null)" 2>/dev/null || true' EXIT

# The same ISO and settings, with the console also on the serial port so that
# the test can type the documented install steps there.
cp "${iso}" "${work}/serial.iso"
podman run --rm -v "${work}:/work" quay.io/coreos/coreos-installer:release \
    iso kargs modify --append console=ttyS0,115200n8 /work/serial.iso

qemu-img create -q -f qcow2 "${work}/disk.qcow2" 40G
vm=(qemu-system-x86_64 -enable-kvm -cpu host -smp 4 -m 8192 -display none
    -drive "file=${work}/disk.qcow2,if=virtio")

echo "== Installing by hand"
python3 "${root}/scripts/vm-install.py" "${vm[@]}" -serial stdio -monitor none \
    -cdrom "${work}/serial.iso" -boot d
rm -f "${work}/serial.iso"

echo "== First boot"
"${vm[@]}" -serial "file:${work}/boot.log" -pidfile "${work}/pid" -daemonize \
    -nic user,model=virtio,hostfwd=tcp:127.0.0.1:2222-:22
python3 "${root}/scripts/vm-login-check.py" || { tail -80 "${work}/boot.log"; exit 1; }
