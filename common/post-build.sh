#!/bin/sh
set -eu

TARGET_DIR="$1"

# Enable login prompt on graphical console tty1 in addition to serial ttyS0
if [ -e "${TARGET_DIR}/etc/inittab" ]; then
    grep -qE '^tty1::' "${TARGET_DIR}/etc/inittab" || \
        sed -i '/GENERIC_SERIAL/a\
tty1::respawn:/sbin/getty -L tty1 0 vt100 # QEMU graphical window' "${TARGET_DIR}/etc/inittab"
fi

# Create mount point for QEMU 9p shared directory
mkdir -p "${TARGET_DIR}/mnt/shared"

# Record OpenRCD build metadata
cat > "${TARGET_DIR}/etc/openrcd-release" <<EOF
NAME="OpenRCD"
PRETTY_NAME="OpenRCD Embedded Linux (Headunit OS)"
BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
EOF
