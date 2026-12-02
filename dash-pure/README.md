# DASH-PURE

DASH-PURE is a small custom boot system for the DASH01 (MediaTek MT6771, round 480×480 screen).
It starts **Android 13 (LineageOS GSI)** in a container, with Pardal as the home screen.
The bootloader on `boot_a` is [**Ninho**](https://github.com/JLTelectronics/ninho), the open boot system:
ignition on → Pardal logo → Pardal, and a tap within 2 seconds opens the Ninho menu
(**Pardal · Linux · Recovery (USB) · Wipe Pardal data · Power off**). You can put your own Linux next to Pardal.

> **Just want to install it?** Follow the [installation guide](../docs/DASH01-INSTALLEREN.md) and use the
> [installer](installer/). The rest of this page is for people who want to build or change DASH-PURE.

## What works
4G (with your own data eSIM), Bluetooth tethering, GPS, Wi-Fi, sound, charging and battery percentage, wake on touch, automatic
start of Pardal when power is applied, screen off after 5 min without power and power-off after 2 hours.
Custom boot logo, boot animation and a recovery screen.

## Folder layout

| Folder | Contents |
|---|---|
| [`installer/`](installer) | `dash_installer.py`: check · backup · verify · install · restore. |
| `initramfs/` | The former Pure `/init` (replaced by Ninho; kept for reference). |
| `container/` | `droid2.sh` builds the Android container (mounts, binds, stubs). |
| `container/herstel/` | Everything that goes onto the device: `go.sh`, `autostart.sh`, `persist.sh`, boot animation, splash. |
| `container/herstel/bediening/` | Remote tap/swipe helpers for testing over USB. |
| `src/` | Small static C programs: recovery screen, touch waker, USB-only shell listener, framebuffer UI. |
| `tools/` | Build helpers: boot-image repack, C cross-compile, push to device, logo/splash generator. |

## How it boots

1. The stock preloader and bootloader load `boot_a`: the DASH-PURE kernel with the Ninho ramdisk. The AVB footer
   of the original `boot_a` stays at the end of the partition: without it the bootloader stops in *red state*.
2. Ninho brings up the watchdog and the screen, shows "Pardal start…" for 2 seconds (tap for the menu) and then
   sets up the USB network (`DASH-PURE-NET`, `10.0.0.1`, shell on port 2323 over USB only).
3. Ninho reads the **autostart package** from the userdata partition, checks its md5 and runs `autostart.sh`.
   No valid package (e.g. during installation): Ninho shows its recovery screen and the USB shell stays available.
4. `go.sh` → `droid2.sh` starts Android `init` in its own PID namespace.
5. Android starts Pardal directly: it is the home screen (HOME). After boot, `go.sh` disables the lock screen,
   adds the Wi-Fi network from `wifi.conf` if Android does not know it yet, and reinstalls Pardal only when the
   package contains a different APK (so there is no second boot logo). The older DashLauncher is skipped;
   set `DASH_LAUNCHER=1` for `droid2.sh` to bring it back.

The Ninho menu works without a computer: **Wipe Pardal data** (asks for a second tap) clears the Android `/data`
so it is rebuilt at the next start, and **Power off** switches the device off.

Storage layout on userdata (`p53`): GSI at the start, the autostart package at 3.5 GiB
(block 917504), a persistent Android `/data` (ext4, 16 GiB) from 4 GiB and, optionally, the Ninho disk with
your own Linux from 24 GiB.

### Persistent `/data` and power loss
In a car the power can disappear at any moment, so `/data` must be ext4 **with a journal**. At every boot
`droid2.sh`:
1. runs `e2fsck -p`; if that refuses ("RUN fsck MANUALLY") it repairs with `e2fsck -fy`;
2. if the file system is still unrepairable, starts Android on a temporary `/data` in RAM instead of
   mounting a broken one (otherwise Android never finishes booting and the boot logo keeps animating);
3. adds a journal with `tune2fs` if it is missing, and grows `/data` to 16 GiB with `resize2fs` if it is
   smaller. Older installations could have ended up with a 4 GiB ext2 (no journal); updating the
   autostart package with `persist.sh` fixes those at the next boot.

A fresh install formats `/data` with the static `mke2fs` straight away (ext4, journal, 16 GiB), without
`orphan_file` and `metadata_csum_seed`, which the 4.19 kernel does not support.

The logs are kept in `/data/local/tmp/data-*.log`.

## Development

Set `DASHPURE` to the path of this folder; the scripts use it to find their files.

```sh
export DASHPURE="$PWD"
```

### Connecting over USB
Connect the DASH01 with USB-C and give the host side of the USB network `10.0.0.2/24`. A shell is
available **only over USB** (never over Wi-Fi or 4G):

```sh
nc 10.0.0.1 2323
```

### Changing scripts, the Pardal APK or the Wi-Fi config
1. Edit the files in `container/` or `container/herstel/`.
2. Run `container/herstel/persist.sh`: it builds the autostart package, sends it to the device,
   writes it to userdata and verifies it.
   The Pardal APK is not part of this repository: `persist.sh` takes it from `PARDAL_APK`
   (default `build/Pardal-dash.apk`).
3. Reboot the device. Re-flashing `boot_a` is only needed when `/init` itself changes.

Wi-Fi credentials go in `container/herstel/wifi.conf` (copy `wifi.conf.voorbeeld`, `chmod 600`).
This file is ignored by git.

### Building
| What | Command |
|---|---|
| C program from `src/` | `tools/mk.sh <name>` (aarch64, musl, static; set `CC` to your cross-compiler) |
| Push and run a binary | `tools/push.sh <name> [args]` |
| Replace `/init` in a boot image | `tools/repack_init.py <in.img> <new-init> <out.img>` |
| Boot logo / splash / boot animation | `tools/logo/mk_pardal_logo.py`, `tools/logo/mk_splash.py` |
| `e2fsck`, `tune2fs`, `mke2fs`, `resize2fs` for `container/herstel/` | `tools/bouw-e2fsprogs.sh`: downloads e2fsprogs 1.47.0, checks its sha256 and builds static aarch64 binaries (natively, in an arm64 docker/podman container, or with `aarch64-linux-gnu-gcc`). Android's own versions cannot be used: `/data` is checked before `/apex` exists. |
| Read Android binary XML (`ABX`) | `tools/abx.py <file>`: prints e.g. `packages.xml` or `users/0.xml` as text |

## Safety rules
- Never write the modem and identity partitions (`nvram`, `nvdata`, `nvcfg`, `proinfo`, `protect1/2`,
  `seccfg`, `persist`, `md1img*`). They hold the IMEI and calibration of your specific device.
- Only the first 2 KB of `para` (the bootloader command block) may be cleared.
- Do not install or run an eSIM manager that can erase profiles unless you know what you are doing.
- Always keep the backup made by the installer. With it, the device can always be restored via BROM.

## Troubleshooting

| Symptom | Check |
|---|---|
| No `10.0.0.1` | Is the host side of the USB network set to `10.0.0.2`? Replug the cable. |
| No 4G | `cat /sys/kernel/ccci/lk_md` must say `Enabled`; the first bytes of `para` must be empty. |
| Wi-Fi does not turn on | `dmesg \| grep WMT`; check `wifi.conf`. |
| Not charging | `/tmp/laden.log` on the device. |
| Screen does not wake on touch | `ps \| grep wekker`, `/tmp/wekker.log`. |
| Red state / boot loop after changing `boot_a` | The AVB footer at the end of `boot_a` is missing. Restore `boot_a` from your backup via BROM; build Ninho images with `--avb-bron <backup>/boot_a.img` (the installer does this). |
| Pardal boot logo keeps animating, Android never starts | Over USB: `grep ^DATA /tmp/droid.out` and `dmesg \| grep loop12`. *"Structure needs cleaning"* or *"mounted filesystem without journal"* = damaged `/data` (see *Persistent `/data` and power loss*); update the autostart package with `persist.sh`. Then check `chroot /droid /system/bin/logcat -d -b crash` for the first crash of `system_server`. |

## Licence
DASH-PURE is licensed under the [GNU GPLv3](../LICENSE).
