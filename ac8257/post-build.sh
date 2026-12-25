#!/bin/sh
set -eu

TARGET_DIR="$1"
ROOT_DIR="$(cd "${BR2_EXTERNAL_OPENRCD_PATH}/.." && pwd)"
KMOD_STAGING="${OPENRCD_AC8257_KMOD_DIR:-${ROOT_DIR}/output/openrcd_ac8257/kernel-modules/lib/modules}"
GPU_BLOBS_STAGING="${OPENRCD_AC8257_GPU_BLOBS_DIR:-${ROOT_DIR}/output/openrcd_ac8257/gpu-blobs}"
FW_SOURCE="${OPENRCD_AC8257_FW_SOURCE:-${AC8257_FW_SOURCE:-}}"

resolve_from_root() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        "~") printf '%s\n' "${HOME}" ;;
        "~/"*) printf '%s\n' "${HOME}/${1#~/}" ;;
        *)  printf '%s\n' "${ROOT_DIR}/$1" ;;
    esac
}

KMOD_STAGING="$(resolve_from_root "${KMOD_STAGING}")"
GPU_BLOBS_STAGING="$(resolve_from_root "${GPU_BLOBS_STAGING}")"
if [ -n "${FW_SOURCE}" ]; then
    FW_SOURCE="$(resolve_from_root "${FW_SOURCE}")"
fi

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
else
    echo "WARNING: AC8257 kernel modules not found at ${KMOD_STAGING}; run ./scripts/build-ac8257-kernel.sh first." >&2
fi

# Auto-extract PowerVR GE8300 firmware + GPU blobs when OPENRCD_AC8257_FW_SOURCE is provided
if [ ! -f "${GPU_BLOBS_STAGING}/lib/firmware/rgx.fw.22.68.54.30" ] && [ -n "${FW_SOURCE}" ]; then
    echo "Extracting AC8257 GPU blobs from ${FW_SOURCE} -> ${GPU_BLOBS_STAGING}..."
    "${ROOT_DIR}/scripts/extract-ac8257-gpu-blobs.sh" "${FW_SOURCE}" -o "${GPU_BLOBS_STAGING}"
fi

# Bundle extracted PowerVR GE8300 firmware + vendor/system Bionic GPU blobs for libhybris
if [ -d "${GPU_BLOBS_STAGING}" ] && [ -n "$(ls -A "${GPU_BLOBS_STAGING}" 2>/dev/null || true)" ]; then
    cp -a "${GPU_BLOBS_STAGING}/." "${TARGET_DIR}/"
else
    echo "WARNING: AC8257 GPU blobs not found at ${GPU_BLOBS_STAGING}; rootfs will lack PowerVR GE8300 firmware/libs." >&2
    echo "         Run: ./scripts/extract-ac8257-gpu-blobs.sh /path/to/ac8257-twrp-backup-or-zip" >&2
    echo "         Or set OPENRCD_AC8257_FW_SOURCE=/path/to/ac8257-twrp-backup-or-zip when running ./scripts/build.sh." >&2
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
