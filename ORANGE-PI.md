# Ozark OS on the Orange Pi 3B

The same system as on the Raspberry Pi 4 (Dash, TrailCommand, lighting,
hotspot, software updates) for the **Orange Pi 3B v2.1** (Rockchip RK3566,
Mali-G52, BCM43456 Wi-Fi/Bluetooth), with the **Waveshare 8" DSI LCD (C)**.

Both boards build from this repository, and each release has both
(docs/RELEASING.md). Releases from 0.2.5 on.

## Build and flash

    ./scripts/build.sh --opi3b
    ./scripts/flash.sh /dev/sdX      # the .wic.bz2 from build/build/tmp/deploy/images/orangepi-3b/

Both boards share the download and shared-state caches, and the Orange Pi
uses the Pi's Cortex-A72 tuning, so after a Pi build only what differs on
this board is built. Give it its own build tree (`OZARK_WORK_DIR`) if you
build both: the two configurations have different layers. Use the host's
Docker engine rather than Docker Desktop's file sharing, through which Yocto
builds fail at random. The SD card layout is the Pi's
(boot, root, rootb, OZARKLOGS, ozarkdata, 8 GB card or larger), with U-Boot
before the first partition where the RK3566 boot ROM looks for it.

The boot ROM tries the board's SPI flash before the SD card. If the SPI flash
holds a bootloader (Orange Pi's own images can write one), that one starts
instead: erase it, or it won't run this card's U-Boot.

Serial console: the 3-pin debug header, **1500000** baud (U-Boot and Linux).

## What's different from the Pi

| | Raspberry Pi 4 | Orange Pi 3B |
|---|---|---|
| Kernel | linux-raspberrypi 6.6 | Rockchip 6.1 (`linux-ozark-rockchip`) |
| Bootloader | Pi firmware, `config.txt` | U-Boot 2026.01, `boot.scr` (`ozark-boot`) |
| SD card in Linux | `/dev/mmcblk0` | `/dev/mmcblk1` |
| GPU | VC4/V3D | Mali-G52 (panfrost) |
| Video decode | `v4l2h264dec` | `v4l2slh264dec` (Hantro VPU on the V4L2 driver, not MPP; openauto 0008, kernel 0002) |
| Wi-Fi/BT | BCM43455 | BCM43456 (`ozark-bcm43456-firmware`): the hotspot and Bluetooth |
| Second Wi-Fi | (USB adapter: a second hotspot band) | RTL8822CE in the M.2 slot: joins Wi-Fi networks (Settings > Network > Wi-Fi); its Bluetooth is ignored |
| DSI panel | `dtoverlay=vc4-kms-dsi-waveshare-panel,8_0_inch` | its own device tree, `rk3566-orangepi-3b-v2.1-ozark-waveshare8.dtb` |

All of it is in `meta-ozark/conf/machine/orangepi-3b.conf` and
`meta-ozark/dynamic-layers/rockchip/`.

### Display

The 3B's 15-pin DSI connector is wired like a Raspberry Pi's: DSI1, two
lanes, with the panel's I2C on `i2c1`. The kernel gets the Raspberry Pi
kernel's Waveshare panel driver (patch 0001) and polled Goodix touch (0002,
the connector has no touch interrupt line), and a device tree with the panel
on DSI1 (0003). HDMI stays on as well. For an HDMI screen only, set in
`local.conf` (or the machine conf):

    OZARK_BOOT_DTB = "rk3566-orangepi-3b-v2.1.dtb"

### Software updates

The same Settings > Update page as on the Pi, with this board's own feed,
`ozark-update-orangepi-3b.json` in each release (the default address from
0.2.5 on; earlier Orange Pi images have none: type
`https://github.com/mycloudllc/OZARK-OS/releases/latest/download/ozark-update-orangepi-3b.json`
into Settings > Update once). The update's sw-description lists its contents
under the board's name (`orangepi-3b`, the first word of `/etc/hwrevision`),
so SWUpdate refuses a Pi update here, nor the other way round, even from a
USB drive. Instead of the Pi's tryboot,
`boot.scr` reads three files on the boot partition:

- `slot.txt`: `slot=a` or `b`, the system that starts
- `tryboot.txt`: `try=b` (say), written by the install
- `tried.txt`: while it exists, `tryboot.txt` is ignored. The install writes
  it; "restart" in Settings > Update removes it, and `boot.scr` writes it
  again as it starts the update. So the update starts once, on that restart
  only. If it doesn't come up and commit (Dash running for 30 s), the next
  start (watchdog, `panic=10`, power) is the old system.

`/etc/ozark/slots.conf` tells `ozark-update` and the update's install script
which kind of board they're on (`LOADER=uboot`, `DISK=/dev/mmcblk1`).

## Not tested on hardware yet

All of it, so far. In particular:

- DSI1 and the panel. The DSI wiring is from Xunlong's own kernel, not from a
  schematic. If the screen stays dark, try HDMI (above) and look for
  `ws-ts-dsi` and `dw-mipi-dsi` in `dmesg`.
- Touch orientation (`touchscreen-inverted-x`, `touchscreen-swapped-x-y`,
  copied from the Pi overlay's 8_0_inch settings).
- Wi-Fi access point mode and 5 GHz on the BCM43456 with Armbian's firmware.
- An update's restart into slot B, and falling back.
