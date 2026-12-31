#!/usr/bin/env bash
# Build the live installer ISO from a published image. Needs podman, skopeo and
# sudo on x86_64 or aarch64 Linux, and about 40 GB of free disk.
# Same method as ucore's own "gen-disk-images" recipe.
#   scripts/build-iso.sh ghcr.io/you/homelab-ucore:stable
set -euo pipefail

image="${1:?usage: build-iso.sh ghcr.io/OWNER/IMAGE:TAG}"
tools_commit=12f696dfec3b4f7fe3c8748433aa2627c0f97367 # the commit ucore pins
name="$(basename "${image%:*}")"
out="$(pwd)/output"
builder=homelab-iso-builder

mkdir -p "${out}"
rm -f "${out:?}/${name:?}.ociarchive"
skopeo copy --remove-signatures "docker://${image}" "oci-archive:${out}/${name}.ociarchive"

trap 'sudo podman rm -f "${builder}" >/dev/null 2>&1 || true' EXIT
sudo podman rm -f "${builder}" >/dev/null 2>&1 || true
sudo podman run --detach --name "${builder}" --entrypoint tail \
    --privileged --security-opt apparmor=unconfined --security-opt label=disable \
    --security-opt seccomp=unconfined --tmpfs /run --tmpfs /tmp \
    --volume /dev:/dev --volume "${out}:/output" --volume /work --volume /var \
    --workdir /work docker.io/library/fedora:latest -f /dev/null

packages=(dosfstools e2fsprogs erofs-utils genisoimage git-core jq osbuild osbuild-ostree
    osbuild-tools podman squashfs-tools xfsprogs)
[[ "$(uname -m)" == x86_64 ]] && packages+=(syslinux-nonlinux)
sudo podman exec "${builder}" dnf -y install "${packages[@]}"

# ucore uses a 6144 MB disk image for hci; allow a little more for our additions.
sudo podman exec "${builder}" bash -euxc "
    git clone https://github.com/coreos/custom-coreos-disk-images /work/tools
    git -C /work/tools checkout ${tools_commit}
    bash /work/tools/custom-coreos-disk-images.sh --osname fedora-coreos \
        --platforms live --metal-image-size 7168 \
        --ociarchive /output/${name}.ociarchive \
        --imgref ostree-unverified-registry:${image}
    mv /work/${name}-live-iso.*.iso /output/
"
rm -f "${out:?}/${name:?}.ociarchive"
sudo chown -R "$(id -u):$(id -g)" "${out}"
(cd "${out}" && sha256sum "${name}"-live-iso.*.iso | tee SHA256SUMS)
