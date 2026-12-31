# Which ucore to build on. Tags: https://projectucore.org/docs/images/
# For an NVIDIA card use ucore-hci:stable-nvidia.
ARG BASE_IMAGE=ghcr.io/ublue-os/ucore-hci:stable

FROM ghcr.io/ublue-os/brew:latest AS brew

FROM scratch AS ctx
COPY build_files /build_files
COPY system_files /system_files

FROM ${BASE_IMAGE}
COPY --from=brew /system_files /
RUN --mount=type=bind,from=ctx,source=/,target=/ctx \
    --mount=type=cache,target=/var/cache/libdnf5 \
    --mount=type=tmpfs,target=/tmp \
    /ctx/build_files/build.sh
RUN ["bootc", "container", "lint"]
