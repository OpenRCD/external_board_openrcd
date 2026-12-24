# Common TWRP shell helpers for OpenRCD AC8257 flashable ZIPs
# Partition conventions and AVB footer handling adapted from LibreHU (https://github.com/LibreHU)

ui_print() {
    if [ -n "${OUTFD:-}" ] && [ -e "/proc/self/fd/${OUTFD}" ] && [ -z "${OPENRCD_TEST:-}" ]; then
        echo "ui_print $1" > "/proc/self/fd/${OUTFD}"
        echo "ui_print" > "/proc/self/fd/${OUTFD}"
    else
        echo "$1"
    fi
}

cleanup() {
    [ -n "${OPENRCD_TEST:-}" ] && return 0
    sync
    rm -rf "${TMP_WORK:-/tmp/openrcd_flash}"
}

abort() {
    ui_print "ERROR: $1"
    cleanup
    exit 1
}

BYNAME="/dev/block/platform/bootdevice/by-name"
SDCARD="${OPENRCD_SDCARD:-/data/media/0}"
BACKUP_DIR="${SDCARD}/OpenRCD/backup"
TMP_WORK="${OPENRCD_TMP:-/tmp/openrcd_flash}"

find_partition() {
    _pn="$1"
    eval "_override=\${OPENRCD_PART_${_pn}:-}"
    if [ -n "${_override}" ]; then
        echo "${_override}"
        return 0
    fi
    for _p in \
        "/dev/block/by-name/${_pn}" \
        "/dev/block/platform/bootdevice/by-name/${_pn}" \
        /dev/block/platform/*/by-name/"${_pn}" \
        /dev/block/platform/*/*/by-name/"${_pn}"; do
        if [ -e "${_p}" ]; then
            echo "${_p}"
            return 0
        fi
    done
    return 1
}

check_device() {
    if [ -n "${OPENRCD_SKIP_DEVICE_CHECK:-}" ]; then
        return 0
    fi
    _dev="$(getprop ro.product.device 2>/dev/null || true)"
    case " ${_dev} " in
        *" ac8257_demo "*|*" UJC201 "*|*" ac8257 "*)
            ui_print "Detected device: ${_dev}"
            ;;
        *)
            abort "Unsupported device '${_dev}' (expected ac8257_demo / AC8257)"
            ;;
    esac
}

vbmeta_byte() {
    _vb="$1"; _off="$2"
    dd if="${_vb}" bs=1 skip="${_off}" count=1 2>/dev/null | od -An -tu1 | tr -d ' '
}

warn_if_verity_enabled() {
    _vb="$(find_partition vbmeta || true)"
    [ -n "${_vb}" ] || return 0
    _magic="$(dd if="${_vb}" bs=1 count=4 2>/dev/null || true)"
    [ "${_magic}" = "AVB0" ] || return 0
    _flags="$(vbmeta_byte "${_vb}" 123)"
    if [ -n "${_flags}" ] && [ $(( _flags & 1 )) -eq 0 ]; then
        ui_print "WARNING: vbmeta HASHTREE_DISABLED bit is NOT set (flags=${_flags})."
        ui_print "If the device fails to boot after flashing system, run in fastboot:"
        ui_print "  fastboot --disable-verity --disable-verification flash vbmeta vbmeta.img"
    else
        ui_print "vbmeta verification/verity disabled (flags=${_flags}): OK"
    fi
}

backup_partition() {
    _part="$1"
    _pn="$2"
    if [ -d "${SDCARD}" ]; then
        mkdir -p "${BACKUP_DIR}"
        _bak="${BACKUP_DIR}/${_pn}-$(date +%Y%m%d-%H%M%S).img"
        ui_print "Backing up ${_pn} -> ${_bak}..."
        dd if="${_part}" of="${_bak}" bs=1048576 2>/dev/null || abort "Failed to back up ${_pn} (is storage full?)"
        sync
        ui_print "Backup saved: ${_bak}"
    else
        ui_print "WARNING: ${SDCARD} not mounted — skipping backup of ${_pn}"
    fi
}

# Flash a raw partition image (e.g. boot.img -> boot)
# Refuses protected partitions (recovery/TWRP, preloader, metazone, nvram).
# Verifies SHA-256 before and after write, and relocates the 64-byte AVB footer
# when writing a 10 MiB boot image onto a 32 MiB (boot32) partition.
flash_raw_image() {
    _img_name="$1"
    _pn="$2"
    _do_backup="${3:-1}"

    case "${_pn}" in
        recovery|preloader|metazone|nvram|proinfo|persist|jancar)
            abort "Refusing to overwrite protected partition '${_pn}' (recovery is reserved for TWRP)"
            ;;
    esac

    _part="$(find_partition "${_pn}")" || abort "Partition '${_pn}' not found"
    rm -rf "${TMP_WORK}/${_pn}"
    mkdir -p "${TMP_WORK}/${_pn}"

    ui_print "Extracting ${_img_name}..."
    unzip -o -q "${ZIPFILE}" "files/${_img_name}" "files/${_img_name}.sha256" -d "${TMP_WORK}/${_pn}" \
        || abort "Failed to extract files/${_img_name} from zip"

    _src="${TMP_WORK}/${_pn}/files/${_img_name}"
    _want="$(cut -d' ' -f1 "${_src}.sha256")"
    _got="$(sha256sum "${_src}" | cut -d' ' -f1)"
    [ "${_got}" = "${_want}" ] || abort "Checksum mismatch for ${_img_name}"

    _isz="$(stat -c %s "${_src}")"
    _psz="$(blockdev --getsize64 "${_part}" 2>/dev/null || stat -c %s "${_part}" 2>/dev/null || echo 0)"
    [ "${_psz}" -gt 0 ] || abort "Cannot determine size of ${_part}"
    [ "${_isz}" -le "${_psz}" ] || abort "Image ${_img_name} (${_isz} B) exceeds partition ${_pn} (${_psz} B)"

    if [ "${_do_backup}" = "1" ]; then
        backup_partition "${_part}" "${_pn}"
    fi

    ui_print "Flashing ${_img_name} (${_isz} bytes) to ${_part}..."
    blockdev --setrw "${_part}" 2>/dev/null || true
    dd if="${_src}" of="${_part}" bs=1048576 2>/dev/null || abort "Failed to write ${_part}"
    sync

    _readback="$(head -c "${_isz}" "${_part}" | sha256sum | cut -d' ' -f1)"
    [ "${_readback}" = "${_want}" ] || abort "Readback verification failed on ${_part}! Restore backup immediately."

    # Relocate 64-byte AVBf footer to the end of partition if partition > image (e.g. boot32)
    if [ "${_psz}" -gt "${_isz}" ] && [ "$(tail -c 64 "${_src}" | head -c 4)" = "AVBf" ] && [ $(( _psz % 64 )) -eq 0 ]; then
        tail -c 64 "${_src}" > "${TMP_WORK}/${_pn}/avb_footer"
        _seek=$(( _psz / 64 - 1 ))
        dd if="${TMP_WORK}/${_pn}/avb_footer" of="${_part}" bs=64 seek="${_seek}" conv=notrunc 2>/dev/null \
            || dd if="${TMP_WORK}/${_pn}/avb_footer" of="${_part}" bs=64 seek="${_seek}" 2>/dev/null \
            || abort "Failed to write AVB footer at end of ${_part}"
        sync
        ui_print "AVB footer relocated to end of ${_pn} (${_psz} bytes)"
    fi

    rm -rf "${TMP_WORK}/${_pn}"
    ui_print "Flashed ${_pn} OK."
}

# Flash OpenRCD ext4 rootfs image onto the AC8257 system partition (3072 MiB)
# and expand the ext4 filesystem to fill the partition.
flash_system_ext4() {
    _img_name="$1"
    _part="$(find_partition system)" || abort "Partition 'system' not found"

    # Ensure system is unmounted before raw block write
    umount /system_root 2>/dev/null || true
    umount /system 2>/dev/null || true

    rm -rf "${TMP_WORK}/system"
    mkdir -p "${TMP_WORK}/system"

    ui_print "Extracting ${_img_name}..."
    unzip -o -q "${ZIPFILE}" "files/${_img_name}" "files/${_img_name}.sha256" -d "${TMP_WORK}/system" \
        || abort "Failed to extract files/${_img_name} from zip"

    _src="${TMP_WORK}/system/files/${_img_name}"
    _want="$(cut -d' ' -f1 "${_src}.sha256")"
    _got="$(sha256sum "${_src}" | cut -d' ' -f1)"
    [ "${_got}" = "${_want}" ] || abort "Checksum mismatch for ${_img_name}"

    _isz="$(stat -c %s "${_src}")"
    _psz="$(blockdev --getsize64 "${_part}" 2>/dev/null || stat -c %s "${_part}" 2>/dev/null || echo 0)"
    [ "${_psz}" -gt 0 ] || abort "Cannot determine size of ${_part}"
    [ "${_isz}" -le "${_psz}" ] || abort "Rootfs image (${_isz} B) exceeds system partition (${_psz} B)"

    ui_print "Writing OpenRCD rootfs (${_isz} bytes) to ${_part}..."
    blockdev --setrw "${_part}" 2>/dev/null || true
    dd if="${_src}" of="${_part}" bs=1048576 2>/dev/null || abort "Failed to write ${_part}"
    sync

    _readback="$(head -c "${_isz}" "${_part}" | sha256sum | cut -d' ' -f1)"
    [ "${_readback}" = "${_want}" ] || abort "Readback verification failed on system partition!"

    rm -rf "${TMP_WORK}/system"

    if command -v e2fsck >/dev/null 2>&1; then
        ui_print "Checking ext4 filesystem on ${_part}..."
        e2fsck -fy "${_part}" >/dev/null 2>&1 || true
    fi
    if command -v resize2fs >/dev/null 2>&1; then
        ui_print "Expanding ext4 filesystem to fill system partition..."
        resize2fs "${_part}" >/dev/null 2>&1 || ui_print "WARNING: resize2fs returned non-zero (rootfs remains usable)"
    fi
    sync
    ui_print "Flashed system rootfs OK."
}
