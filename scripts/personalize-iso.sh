#!/usr/bin/env bash
# Put first-boot settings into the ISO. Needs Docker or Podman.
#   scripts/personalize-iso.sh path/to/installer.iso
# Uses config/homelab.local.bu if you made one, otherwise config/homelab.bu.
set -euo pipefail

iso="${1:?usage: personalize-iso.sh ISO}"
root="$(cd "$(dirname "$0")/.." && pwd)"
[[ -f "${iso}" ]] || { echo "No such file: ${iso}" >&2; exit 1; }
settings="${root}/config/homelab.local.bu"
[[ -f "${settings}" ]] || settings="${root}/config/homelab.bu"
if grep -qE '^[^#]*YOUR_' "${settings}"; then
    echo "${settings} still has a YOUR_... placeholder." >&2
    exit 1
fi
engine="$(command -v podman || command -v docker)" || { echo "Install Podman or Docker." >&2; exit 1; }

iso_dir="$(cd "$(dirname "${iso}")" && pwd)"
iso_name="$(basename "${iso}")"
work="$(mktemp -d "${root}/config/.build.XXXXXX")"
trap 'rm -rf "${work:?}"' EXIT

butane() {
    "${engine}" run --rm -i --security-opt label=disable -v "${work}:/work" \
        quay.io/coreos/butane:release --strict --files-dir /work
}
butane < "${settings}" > "${work}/homelab.ign"
butane < "${root}/config/live.bu" > "${work}/live.ign"

"${engine}" run --rm --security-opt label=disable -v "${work}:/work" -v "${iso_dir}:/iso" \
    quay.io/coreos/coreos-installer:release iso customize --force \
    --live-ignition /work/live.ign -o "/iso/ready-${iso_name}" "/iso/${iso_name}"
echo "Wrote ${iso_dir}/ready-${iso_name} with the settings from ${settings##*/}."
