# OpenRCD — Board Support (`OpenRCD/external_board_openrcd`)

Board support files, rootfs overlays, kernel config fragments, container build definitions, and TWRP installer helpers for OpenRCD targets:

- `common/` — Shared rootfs overlay (ALSA `dmix`, Wi-Fi/Bluetooth/UI init scripts, `eudev` USB storage automount rules) and post-build hooks.
- `qemu-x86_64/` — Linux kernel configuration fragment (`VirtIO-GPU`/VirGL DRM, SocketCAN `vcan`, USB audio/HID/storage, Bluetooth).
- `ac8257/` — AutoChips AC8257 `Containerfile`, `post-build.sh`, `device_table.txt`, early `bootmenu` handoff `rootfs-overlay` (`openrcd-early-init`, `inittab`, `fstab`), Linux `4.9.337` GCC 15+ host header patch, TWRP flash helpers (`twrp/twrp-common.sh`), and `PARTITIONS.md`.
