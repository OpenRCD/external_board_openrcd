# AutoChips AC8257 (Jancar UJC201 / JAC_8258C) Partition Layout & Flashing Guide

Derived from LibreHU (`android_device_alps_ac8257_demo` `recovery.fstab` and `scatter/AC8257_*_Android_scatter.txt`) and `android_kernel_autochips_ac8257_4.9` (`docs/BUILD.md`, `tools/ac8257/repack_boot.py`).

## 1. Partitions Used by OpenRCD

Block device base path in TWRP and Android/Linux:
`/dev/block/platform/bootdevice/by-name/<name>`

| Partition | Stock Offset | Stock Size | `boot32` Size | Type | OpenRCD Usage |
|---|---:|---:|---:|---|---|
| **`boot`** | `0x1F200000` | **10 MiB** (`0xA00000`) | **32 MiB** (`0x2000000`) | Raw Android boot v1 | **Flashed by OpenRCD** (`boot_openrcd_ac8257.img`: AC8257 Linux 4.9.337 `want_initramfs` kernel + **inbuilt boot menu** ramdisk + stock AVB footer) |
| **`system`** | `0xA1000000` | **3072 MiB** (`0xC0000000`) | **3072 MiB** | `ext4` (system-as-root) | **Flashed by OpenRCD** (`rootfs.ext4`, mounted as `/` by the kernel inbuilt boot menu and handed off to `/init -> /sbin/init`, expanded via `resize2fs`) |
| **`recovery`** | `0x108000` | **32 MiB** (`0x2000000`) | **32 MiB** | Raw Android boot v1 | **Strictly reserved for TWRP recovery itself** (never overwritten by OpenRCD; accessible at every boot from the kernel inbuilt boot menu or bezel `BACK` key) |
| **`userdata`** | `0x1A0000000` | Remainder of eMMC | Remainder | `ext4` | Optional persistent user storage mounted at `/mnt/userdata` (also holds `/data/media/0/OpenRCD/backup/`) |
| **`cache`** | `0x185000000` | 432 MiB | 432 MiB | `ext4` | Safe to wipe; unused by OpenRCD |

## 2. Critical Partitions to PRESERVE (Do NOT Overwrite!)

| Partition(s) | Device Path | Size | Why It Must Be Preserved |
|---|---|---:|---|
| **`preloader`** | `/dev/block/mmcblk0boot0` (`EMMC_BOOT_1`) | 256 KiB | RAM-timing specific 1st-stage bootloader. **NEVER flash from TWRP** (instant hard-brick). |
| **`metazone`** | `by-name/metazone` | 1 MiB | Factory display rotation (`0x10033`), screen timing, camera format, CarPlay certificate. |
| **`jancar`** | `by-name/jancar` | 515 MiB | Factory touchscreen calibration (`pointercal.xml`) and Jancar unit config. Mounted read-only at `/mnt/jancar`. |
| **`nvram`, `nvdata`, `nvcfg`, `protect1`, `protect2`, `proinfo`, `persist`, `seccfg`** | `by-name/*` | 3–64 MiB | Unique device identifiers, Wi-Fi/BT/RF calibration (MT6631), IMEI/MAC, unlock state. |
| **`dtbo`** | `by-name/dtbo` | 8 MiB (1 MiB in `boot32`) | Stock board Device Tree Overlay (`UJC201_64`) applied by LK. |
| **`vbmeta`** | `by-name/vbmeta` | 8 MiB | AVB root metadata. See AVB notes below before modifying `system`/`vendor`. |
| **`lk`, `lk2`, `tee1`, `tee2`, `scp1/2`, `sspm_1/2`, `spmfw`, `md1img`, `arm2`, `logo`, `para`** | `by-name/*` | 0.5–100 MiB | Bootloader (LK), TrustZone, modem, fast-reverse-camera ARM9 (`arm2`), boot splash, BCB (`para`). |

## 3. AC8257 Boot & AVB Caveats

1. **Kernel Inbuilt Boot Menu (`want_initramfs` + `tools/ac8257/bootmenu`) & System-as-Root Handoff**:
   In normal boot mode, LK appends `skip_initramfs ro rootwait init=/init`. `scripts/build-ac8257-kernel.sh` enables the LibreHU kernel inbuilt boot menu (`AC8257_ENABLE_BOOTMENU=1`) via `tools/ac8257/bootmenu_image.py`, which patches `skip_initramfs` -> `want_initramfs` in the kernel image and bundles a freestanding `aarch64` graphical `/init` ramdisk (`TWRP` / `Normal boot` / `Fastboot`, 3-second autoboot countdown; tapping pauses; bezel `HOME` = boot OS, `BACK` = TWRP). When booting `system`, `bootmenu` mounts `PARTNAME=system`, moves it to `/`, and `execve`s OpenRCD's `/init -> /sbin/init` (where `/sbin/openrcd-early-init` mounts `devtmpfs` on `/dev`, clears `BLKROSET`, and remounts `/` read-write). If `system` cannot be mounted or `/init` fails, `bootmenu` automatically reboots into TWRP recovery.
2. **AVB Footer on `boot` and `recovery`**:
   The stock LK rejects any `boot` or `recovery` image lacking a valid `AVBf` footer in the **last 64 bytes of the partition** pointing to a `vbmeta` signed with Jancar's key. `tools/ac8257/repack_boot.py` preserves the stock `vbmeta` footer from `boot_template_250718.img` (or `recovery_stock_vbmeta_250718.bin`) — an unlocked bootloader accepts the hash mismatch as long as the key matches.
   If your unit has migrated to the **32 MiB `boot` partition** (`librehu_boot32_twrp.zip`), our TWRP flash script automatically copies the 64-byte `AVBf` footer to the end of the 32 MiB partition so LK can find it.
3. **Disable dm-verity Before Flashing `system`**:
   Before flashing a custom `system` image, ensure dm-verity is disabled on `vbmeta` (via fastboot from PC):
   ```bash
   fastboot --disable-verity --disable-verification flash vbmeta vbmeta_backup.img
   ```
4. **Always Take a Full SP Flash Tool Readback Backup First**:
   Platform in SP Flash Tool is `MT6761` (used by AC8257). Never use *Format All* or *Firmware Upgrade* — only *Readback* and *Download Only*:
   - `EMMC_BOOT_1`: `0x0`, length `0x400000` (`preloader`)
   - `EMMC_USER`: `0x0`, length `0x1A0000000` (`pgpt` through `cache`, everything except `userdata`)
   - `EMMC_USER`: `D - 0x4000000`, length `0x4000000` (`otp`, `flashinfo`, `sgpt`)

## 4. Recommended Testing & Flashing Workflow

1. **Back up** full eMMC with SP Flash Tool, and back up `boot` + `system` + `vendor` + `vbmeta` + `metazone` + `jancar` in TWRP (keep TWRP permanently installed in `recovery`). Pass that TWRP backup directory (or a `.zip` archive of it) to `./scripts/extract-ac8257-gpu-blobs.sh /path/to/ac8257-twrp-backup-or-zip` (or via `OPENRCD_AC8257_FW_SOURCE`) before/during the rootfs build so the PowerVR GE8300 firmware and Bionic GPU libraries are bundled.
2. **Flash OpenRCD via TWRP** using the zips generated in `dist/ac8257/` by `./scripts/pack-twrp-zip.sh`:
   - `openrcd-ac8257-full-*.zip` — flashes `boot` (with inbuilt boot menu enabled) and `system` (with automatic `boot` backup + SHA-256 verification + `resize2fs`)
   - `openrcd-ac8257-kernel-*.zip` — updates `boot` only (inbuilt boot menu enabled)
   - `openrcd-ac8257-rootfs-*.zip` — updates `system` only
   - `openrcd-ac8257-restore-boot-*.zip` — restores the most recent `boot` backup from `/data/media/0/OpenRCD/backup/`
