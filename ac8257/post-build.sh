#!/bin/sh
set -eu

TARGET_DIR="$1"
ROOT_DIR="$(cd "${BR2_EXTERNAL_OPENRCD_PATH}/.." && pwd)"
KMOD_STAGING="${ROOT_DIR}/output/openrcd_ac8257/kernel-modules/lib/modules"
GPU_BLOBS_STAGING="${ROOT_DIR}/output/openrcd_ac8257/gpu-blobs"

# CRITICAL for AC8257 system-as-root boot:
# The MediaTek/AutoChips LK bootloader passes "skip_initramfs ro rootwait init=/init".
# Buildroot installs BusyBox init at /sbin/init, so symlink /init -> /sbin/init.
ln -sfn /sbin/init "${TARGET_DIR}/init"

# Create mount points for AC8257 persistent/factory partitions
mkdir -p \
    "${TARGET_DIR}/mnt/jancar" \
    "${TARGET_DIR}/mnt/persist" \
    "${TARGET_DIR}/mnt/nvdata" \
    "${TARGET_DIR}/mnt/userdata" \
    "${TARGET_DIR}/mnt/vendor" \
    "${TARGET_DIR}/mnt/shared"

# Bundle built AC8257 kernel modules if ./scripts/build-ac8257-kernel.sh has already run
if [ -d "${KMOD_STAGING}" ]; then
    mkdir -p "${TARGET_DIR}/lib/modules"
    cp -a "${KMOD_STAGING}/." "${TARGET_DIR}/lib/modules/"
fi

# Bundle extracted PowerVR GE8300 firmware + vendor/system Bionic GPU blobs for libhybris
if [ -d "${GPU_BLOBS_STAGING}" ]; then
    cp -a "${GPU_BLOBS_STAGING}/." "${TARGET_DIR}/"
fi

# Record OpenRCD AC8257 build metadata
cat > "${TARGET_DIR}/etc/openrcd-release" <<EOF
NAME="OpenRCD"
PRETTY_NAME="OpenRCD Embedded Linux (AC8257 Headunit + PowerVR GE8300 libhybris)"
TARGET_DEVICE="ac8257_demo"
TARGET_ARCH="aarch64"
GPU_STACK="PowerVR GE8300 (DDK 1.10@5130912) via libhybris"
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EOF
