#!/bin/sh
# OpenRCD fast USB mass-storage auto-mounter (FAT32, exFAT via FUSE, NTFS, ext4)

ACTION="$1"
DEVNAME="$2"
DEVPATH="/dev/${DEVNAME}"
MOUNT_ROOT="/media/usb"
MOUNT_DIR="${MOUNT_ROOT}/${DEVNAME}"
STAMP="/run/openrcd/usb_stamp"

[ -n "${DEVNAME}" ] || exit 0
mkdir -p "${MOUNT_ROOT}" /run/openrcd

if [ "${ACTION}" = "remove" ]; then
    if mountpoint -q "${MOUNT_DIR}" 2>/dev/null || grep -q " ${MOUNT_DIR} " /proc/mounts 2>/dev/null; then
        umount -l "${MOUNT_DIR}" 2>/dev/null || true
    fi
    rmdir "${MOUNT_DIR}" 2>/dev/null || true
    date +%s > "${STAMP}" 2>/dev/null || true
    exit 0
fi

[ "${ACTION}" = "add" ] || exit 0
[ -b "${DEVPATH}" ] || exit 0

# Skip whole-disk device if it has child partitions
case "${DEVNAME}" in
    sd[a-z])
        for part in "/sys/block/${DEVNAME}/${DEVNAME}"*; do
            [ -e "${part}" ] && exit 0
        done
        ;;
esac

if [ -n "${ID_FS_USAGE:-}" ] && [ "${ID_FS_USAGE}" != "filesystem" ]; then
    exit 0
fi

# Skip already mounted devices
if grep -q "^${DEVPATH} " /proc/mounts 2>/dev/null; then
    exit 0
fi

FSTYPE="${ID_FS_TYPE:-}"
if [ -z "${FSTYPE}" ] && command -v blkid >/dev/null 2>&1; then
    FSTYPE="$(blkid -s TYPE -o value "${DEVPATH}" 2>/dev/null || true)"
fi

mkdir -p "${MOUNT_DIR}"
mounted=0

case "${FSTYPE}" in
    vfat|msdos)
        mount -t vfat -o rw,noatime,utf8,iocharset=iso8859-1 "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        if [ "${mounted}" -eq 0 ]; then
            mount -t vfat -o ro,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        fi
        ;;
    exfat)
        if command -v mount.exfat-fuse >/dev/null 2>&1; then
            mount.exfat-fuse -o rw,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
            if [ "${mounted}" -eq 0 ]; then
                mount.exfat-fuse -o ro "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
            fi
        else
            mount -o ro,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        fi
        ;;
    ntfs)
        if command -v ntfs-3g >/dev/null 2>&1; then
            ntfs-3g -o rw,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
            if [ "${mounted}" -eq 0 ]; then
                ntfs-3g -o ro "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
            fi
        else
            mount -o ro,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        fi
        ;;
    *)
        mount -o rw,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        if [ "${mounted}" -eq 0 ]; then
            mount -o ro,noatime "${DEVPATH}" "${MOUNT_DIR}" 2>/dev/null && mounted=1
        fi
        ;;
esac

if [ "${mounted}" -eq 1 ]; then
    date +%s > "${STAMP}" 2>/dev/null || true
else
    rmdir "${MOUNT_DIR}" 2>/dev/null || true
fi
exit 0
