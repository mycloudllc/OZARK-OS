# Ozark OS

A touchscreen car head unit built on a Raspberry Pi 4 or an Orange Pi 3B. It runs **Ozark OS**, a custom
Yocto (Scarthgap) Linux distribution. Ozark OS boots straight into a customised
[OpenDash (Dash)](https://github.com/openDsh/dash) with Android Auto, FM/AM radio,
Bluetooth and local music, OBD-II vehicle data, vehicle controls for the TrailCommand hub,
and RGB lighting, and can be controlled from a phone with the **Ozark Remote** app.

Every release is built for both boards: the **Raspberry Pi 4** and the **Orange Pi 3B v2.1**
([ORANGE-PI.md](ORANGE-PI.md)).

![Overview](docs/screenshots/overview.png)

## Download

Ready-made images are on the [Releases](https://github.com/mycloudllc/OZARK-OS/releases) page:

| File | |
|---|---|
| `ozark-os-rpi4-<version>-<build>.img.bz2` (+ `.img.bmap`) | Raspberry Pi 4: write to an SD card (8 GB or larger), e.g. with balenaEtcher or `bmaptool` |
| `ozark-os-opi3b-<version>-<build>.img.bz2` (+ `.img.bmap`) | Orange Pi 3B v2.1, the same way |
| `ozark-os-<board>-<version>-<build>.swu` | The same version as a software update, for that board only: copy to a USB drive and install from Settings > Update, keeping your settings. Radios also find it online |
| `ozark-update.json`, `ozark-update-orangepi-3b.json` | The update feeds radios check (Pi 4, Orange Pi) |
| `ozark-remote-<version>.apk` | The Ozark Remote phone app for Android ([remote/](remote/)) |

Release images have no serial login, and SSH is off: Settings → Network → Enable SSH turns it on: it explains the risk, then asks for a root password twice (both kept through updates); the same button then reads Disable SSH. Dev images (below) have SSH on, with no password.

![hello-ozark at 800×480](branding/hello-ozark-preview.png)

- **Android Auto**, wired or wireless, through OpenAuto and aasdk. A quick view in the
  control bar shows the next turn and what's playing.
- **Radio**: FM and AM via RTL-SDR, with six presets per band (tap to tune, hold to save).
- **Bluetooth player**: track details, album art and progress from your phone (AVRCP).
- **Local player**: browse folders on the SD card or a USB drive, with embedded cover art.
  Plays MP3, FLAC, Ogg/Opus and WAV.
- **TrailCommand**: live vehicle data and controls from the TrailCommand hub, on the Accessories
  page. Covers switches, tyres, service log and power flow.
- **Lighting** (Accessories): interior front, interior rear and exterior RGBIC zones, with patterns and music
  sync. Drives the Ozark ESP32 firmware or a [WLED](https://kno.wled.ge) controller over Wi-Fi,
  USB (JSON) or USB (Adalight).
- **Vehicle**: speed, rpm, temperatures, battery, fuel and more from the OBD-II port (ELM327
  adapter on USB or Bluetooth, or CAN), trouble codes (read and clear), tire pressures from
  Bluetooth LE sensors or the TrailCommand hub, and dark mode with the headlights
  ([vehicle/](vehicle/)).
- **Camera**: a USB or network (RTSP) camera filling the page, with parking guide lines, mirror
  and next-camera controls over the picture.
- **Bluetooth**: pair, connect and forget phones, and add OBD adapters and tire sensors, all from
  the touchscreen.
- **Phone app**: the Ozark Remote app (Android and iOS) controls media, radio, volume, lights,
  vehicle data and settings over the radio's Wi-Fi or Bluetooth LE, paired once with a code on
  the radio's screen ([remote/](remote/)).
- **Network**: Wi-Fi hotspot (used by wireless Android Auto) on 5 GHz, plus 2.4 GHz with a USB
  Wi-Fi adapter; Ethernet, LTE modem and internet sharing.
- **Equalizer**: 10-band, system-wide.
- **Software updates**: install a new version from Settings, online or from a USB drive. Updates are
  signed, install alongside the running system, keep every setting, and roll back by themselves
  if the new version doesn't start.
- **Module updates**: the lighting controller, the OBD reader and other ESP32 boards on USB or the
  radio's Wi-Fi get the firmware that comes with each Ozark OS version, from Settings → Update
  ([modules/](modules/)).
- **On-screen keyboard**: works for every text box, plugin settings included.
- **Boot**: a branded splash from power-on until Dash is drawn, then quiet.
- **Material 3 look**, light and dark mode, with the colour scheme made from any accent colour on
  a colour wheel.

## Screenshots

Taken on a PC build with a simulated truck, phone and lighting controller, at the radio's own
settings: 1280x800, text at 180 DPI and the layout at 1.25x (`QT_FONT_DPI` and `DASH_UI_SCALE` in
`/etc/default/ozark-display`).

### Overview

| Overview | Overview (light) |
|---|---|
| ![Overview](docs/screenshots/overview.png) | ![Overview, light](docs/screenshots/overview-light.png) |
| **A low tire and a trouble code** | **The Alerts tile's pop-up** |
| ![Overview with alerts](docs/screenshots/overview-low-tire.png) | ![Alerts pop-up](docs/screenshots/overview-alerts.png) |
| **Incoming call** | |
| ![Incoming call](docs/screenshots/phone-call.png) | |

### Media

| Radio | Radio (light) |
|---|---|
| ![Radio](docs/screenshots/radio.png) | ![Radio, light](docs/screenshots/radio-light.png) |
| **Bluetooth** | **Local music** |
| ![Bluetooth](docs/screenshots/bluetooth.png) | ![Local music](docs/screenshots/local-player.png) |
| **Equalizer** | **Android Auto** |
| ![Equalizer](docs/screenshots/equalizer.png) | ![Android Auto](docs/screenshots/android-auto.png) |

### Vehicle and camera

| Gauges | Trouble codes |
|---|---|
| ![Gauges](docs/screenshots/vehicle-gauges.png) | ![Trouble codes](docs/screenshots/vehicle-diagnostics.png) |
| **Tires** | **Camera, nothing connected** |
| ![Tires](docs/screenshots/vehicle-tires.png) | ![Camera](docs/screenshots/camera.png) |
| **Camera with guide lines** (GStreamer's test picture) | |
| ![Camera view](docs/screenshots/camera-view.png) | |

### Accessories

Lighting and TrailCommand, switched from the column on the left.

| Lighting | Lighting (light) |
|---|---|
| ![Lighting](docs/screenshots/lighting.png) | ![Lighting, light](docs/screenshots/lighting-light.png) |
| **TrailCommand: batteries** | **Controls** |
|---|---|
| ![TrailCommand](docs/screenshots/trailcommand.png) | ![Controls](docs/screenshots/trailcommand-controls.png) |
| **History** | **Power flow** |
| ![History](docs/screenshots/trailcommand-history.png) | ![Power flow](docs/screenshots/trailcommand-power.png) |
| **Tires** | **Service log** |
| ![Hub tires](docs/screenshots/trailcommand-tires.png) | ![Service log](docs/screenshots/trailcommand-service.png) |

### Settings

| Settings | General |
|---|---|
| ![Settings](docs/screenshots/settings-home.png) | ![General settings](docs/screenshots/settings-main.png) |
| **Android Auto** | |
| ![Android Auto settings](docs/screenshots/settings-android-auto.png) | |
| **Bluetooth** | **Network** |
| ![Bluetooth settings](docs/screenshots/settings-bluetooth.png) | ![Network settings](docs/screenshots/settings-network.png) |
| **Lighting** | **Vehicle** |
| ![Lighting settings](docs/screenshots/settings-lighting.png) | ![Vehicle settings](docs/screenshots/settings-vehicle.png) |
| **Date and time** | **Software update** |
| ![Date and time](docs/screenshots/settings-datetime.png) | ![Software update](docs/screenshots/settings-update.png) |
| **Module updates** | **About** |
| ![Module updates](docs/screenshots/settings-modules.png) | ![About](docs/screenshots/settings-about.png) |
| **Theme colour** | **On-screen keyboard** |
| ![Theme colour](docs/screenshots/theme-colour.png) | ![Keyboard](docs/screenshots/keyboard.png) |
| **Pairing the phone app** | |
| ![Pairing](docs/screenshots/pairing.png) | |

## Hardware

| Part | Notes |
|---|---|
| Raspberry Pi 4 | Use a solid 5 V / 3 A supply; undervoltage causes glitches. |
| microSD card, 8 GB or more | Two system slots for updates, plus a data partition that fills the rest |
| Waveshare 8" DSI touchscreen | 1280×800, Goodix touch (default). The official 7" display works with `--rpi7`. |
| RTL-SDR USB dongle | FM/AM radio |
| ESP32 dev board | Lighting controller: the Ozark firmware on USB serial ([lighting/](lighting/)), or WLED over Wi-Fi or USB |
| USB Wi-Fi adapter (optional) | Adds a 2.4 GHz hotspot. AP mode needed: MT7610U, MT7612U, MT7921AU or Ralink |
| LTE modem (optional) | Any ModemManager-supported USB modem, such as Quectel or Sierra |
| USB microphone (optional) | For Android Auto voice. Without one, the mic is skipped. |
| TrailCommand hub | Vehicle data and controls, over the network |
| OBD-II adapter (optional) | ELM327 on USB or Bluetooth, or a CAN transceiver (SocketCAN) |
| Bluetooth LE tire sensors (optional) | The common "BLE TPMS" valve-cap or internal sensors |

## Repository layout

```
kas/                    kas build configs (Pi 4, dev add-on, 7" display, QEMU, sstate mirror)
meta-ozark/             The Yocto layer: distro, image, Dash/OpenAuto recipes and patches, services
  recipes-dash/         OpenDash, OpenAuto, aasdk and their libraries (patches in */files/)
  recipes-connectivity/ ozark-hotspot, ozark-network, USB Wi-Fi firmware, BlueZ setup
  recipes-multimedia/   ozark-audio (PipeWire), ozark-eq10 (equalizer)
  recipes-ozark/        ozark-lightd (lighting daemon), ozark-modulesd, ozark-logs, ozark-update, ozark-data, ozark-swu
  recipes-devtools/     python3-esptool (writes ESP32 firmware over USB)
  recipes-support/      SWUpdate configuration (signed updates, no U-Boot)
  classes/              ozark-slots: the A/B system slot layout
  recipes-graphics/     ozark-display (Qt/EGLFS environment), Barlow Condensed font
opendash-trailcommand/  TrailCommand plugin for Dash (the Accessories page)
vehicle/                ozark-vehicled: OBD-II, trouble codes, tire sensors, headlight input
remote/                 ozark-remoted (the radio's side), the Ozark Remote app (Flutter), PROTOCOL.md
lighting/               Lighting plugins, ozark-lightd daemon, ESP32 firmware
modules/                ozark-modulesd: updates the ESP32 boards connected to the radio; bundled firmware
branding/               Logo, badge and splash sources
scripts/                build.sh, flash.sh, run-qemu.sh, make-splash.sh, make-keys.sh, make-release.sh,
                        build-module-firmware.sh
docs/                   Build guide and screenshots
```

## Build host

Any x86-64 Linux PC (or WSL2 on Windows) with:

- **Docker or Podman**, git, bash, curl. Nothing Yocto-specific — it all runs in the kas container.
- **~100 GB free disk**, ideally on an SSD. More RAM and cores = faster.
- On WSL2: keep this repo inside your Linux home (e.g. `~/ozark-os`), **not** under `/mnt/c`. Builds from a Windows drive are painfully slow.

The first build takes a few hours (it compiles a toolchain, kernel, Qt…).
Later builds reuse `cache/sstate` and take minutes.

## Quick start

```bash
git init && git add -A && git commit -m "initial"   # kas finds meta-ozark through git
./scripts/build.sh                 # Ozark OS with Dash, TrailCommand and lighting
./scripts/flash.sh /dev/sdX        # write the image to an SD card
./scripts/make-release.sh          # an update for Settings > Update (.swu + feed), by hand
```

`build.sh` downloads `kas-container` 5.5 on first run if it isn't installed.
Caches default to `cache/downloads` and `cache/sstate`; point them at a big
disk with `OZARK_DL_DIR` / `OZARK_SSTATE_DIR`.

Other commands:

**Releases** are built by GitHub: push a version tag (`v0.3.0`), and a build machine of yours
builds the signed update and publishes it as a GitHub Release. Radios check the newest release by
default. Setting up the build machine and the signing key: **[docs/RELEASING.md](docs/RELEASING.md)**.

## Changes to OpenDash

Ozark OS builds upstream [openDsh/dash](https://github.com/openDsh/dash) and
[openDsh/openauto](https://github.com/openDsh/openauto), with the patches below.
Everything is in `meta-ozark/recipes-dash/*/files/`, applied in order.

### Dash

| # | Change |
|---|---|
| `./scripts/build.sh shell` | BitBake shell in the container (`bitbake`, `devtool`, `bitbake -e`…) |
| `./scripts/build.sh sdk` | Cross-SDK installer for building apps on your PC |
| `./scripts/build.sh lock` | Pin every layer to its current commit (`kas/ozark-rpi4.lock.yml`) — do this once a build works |
| `./scripts/build.sh --release` | Image **without** the dev fragment (no serial login or empty password; SSH off until Settings → Network → SSH) |

## Milestones

### 1. Base image boots
- [ ] `./scripts/build.sh --base` completes
- [ ] Flash, boot, log in as `root` (no password) over serial (GPIO 14/15, 115200 8N1) or `ssh root@<pi-ip>`

### 2. Ozark boot splash
- [ ] No rainbow square at power-on (`disable_splash=1`)
- [ ] No kernel text or Tux logo on screen (`quiet logo.nologo vt.global_cursor_default=0`)
- [ ] Ozark logo appears centred on deep green, then a login prompt

Expect 1–3 s of black before the logo — the Pi bootloader can't show a custom
image, and psplash starts once the kernel is up.

### 3. Hello-world Qt app at boot
- [ ] `./scripts/build.sh` (default `ozark-image`) completes
- [ ] Splash hands over to the hello-ozark screen with no login prompt
- [ ] Barlow Condensed fonts render (not a fallback font)
- [ ] "Tap to test touch" counts taps on the touchscreen
- [ ] `systemctl restart hello-ozark` brings it back; killing it restarts it in 2 s

### 4. OpenDash head unit
`ozark-image` starts [OpenDash](https://github.com/openDsh/dash) (`opendash.service`) with
two plugins built straight from this repo, both on by default
(`meta-ozark/recipes-dash/opendash/files/dash.conf`):
**TrailCommand** (`opendash-trailcommand/`, Vehicle page) and **Interior Lighting** +
**Exterior Lighting** (launcher page). The lighting tabs talk over D-Bus to `ozark-lightd`, which
drives one ESP32 with three LED outputs (interior front/rear, exterior): see [lighting/](lighting/README.md),
including the firmware. It can drive a WLED controller instead (Settings > Lighting).

Ozark additions to Dash (patches `0001`–`0011` in `recipes-dash/opendash/files/`):

| What | Where | Patch |
|---|---|---|
| Seamless splash: Ozark logo from power-on to Dash, no black gap | `opendash.service`, `DASH_SPLASH_*` | 0003 |
| Mouse pointer shows when used, hides after 3 s, never for touch | `DASH_CURSOR_AUTOHIDE` | 0004 |
| No exit/minimize/shut down; the power button only restarts (with confirmation) | | 0005 |
| Control bar shows Android Auto's next turn and now playing | Settings > Layout > control bar | 0006 |
| Volume OSD; Volume Up/Down/Mute keys work (USB knobs, wheel adapters); Bluetooth connect/disconnect toast | | 0007 |
| **Phone** page: pair (code confirmation), connect, forget; trusted phones reconnect at start | Phone in the left rail | 0008 |
| **Media > Equalizer**: 10 bands, 31 Hz–16 kHz, ±12 dB, presets + Custom | | 0009 |
| Volume changes no longer block the UI | | 0010 |
| **Settings > Lighting**: lighting controller status, port override, strip setup | | 0011 |

The audio side (`recipes-multimedia/ozark-audio`, `ozark-eq10`): one system-wide PipeWire
with WirePlumber and its PulseAudio server (at `/run/pulse/native`, for Dash, OpenAuto and
RtAudio). The equalizer is a filter-chain running the ozark-eq10 LADSPA plugin, the default
output (sink `ozark_eq`), which Dash drives with `pw-cli set-param`. The Orange Pi 3B's onboard
mic (`alsa_input.rk809`) is the default input. Bluetooth is PipeWire's own: the radio is an
A2DP sink and the phone's hands-free unit (HFP, native backend, no oFono), so the phone's music
and the caller's voice play to the default output (wideband/HD voice calls), and the mic goes
to the phone through WebRTC echo cancelling (`ozark_ec.source`, referenced to what the card
plays), RNNoise noise removal (`rnnoise-ladspa`) and a look-ahead limiter (`ozark_limiter`):
`ozark_call_mic`. Everything
runs at 48 kHz. The Broadcom adapters' call audio (SCO) is routed over HCI at boot
(`recipes-connectivity/bluez5`, `ozark-bt-sco`).
BlueZ (`recipes-connectivity/bluez5`): the unit is **TrailCommand Radio** (`files/main.conf`),
car-audio device class, and `bluetoothd` starts even before an adapter appears.

Checked in QEMU: splash handover, plugins load, Android Auto bar (simulated data), OSD and
volume keys, pairing end to end with a virtual phone (`btvirt`), equalizer presets reaching
the filter. **Still to check on a Pi:**
- [ ] Android Auto over USB (needs the phone and hardware H.264 decode)
- [ ] TrailCommand connects to the hub
- [ ] Phone music and calls through the speakers (calls need a microphone)
- [ ] Equalizer by ear; lighting controller (flash `lighting/firmware`, all three outputs); touch hides the pointer
- [ ] Boot to Dash within 15–20 s (`systemd-analyze blame` is on dev images)

| Recipe | Source | Ozark changes |
|---|---|---|
| `opendash` | openDsh/dash `develop` | Patches above; installed under `/usr/lib/opendash`, command `opendash` (`/usr/bin/dash` is a shell) |
| `openauto` | openDsh/openauto `develop` | GStreamer video path; sysroot find modules; `autoapp` in its own package |
| `aasdk` | openDsh/aasdk `develop` | OpenSSL 3 fix (from Dash's `patches/`) |
| `qt-gstreamer` | GStreamer/qt-gstreamer `master` | Dash's two patches; QtQuick2 video sink forced on |
| `rtaudio` 5.2.0, `h264bitstream`, `bluez-qt` + `extra-cmake-modules` 5.115 | upstream | none |

aasdk, OpenAuto and Dash are built as C++17 and link Protobuf through `protobuf.pc`:
Scarthgap's Protobuf 4.25 depends on Abseil, which CMake's stock `FindProtobuf` doesn't link.
Qt is built with xkbcommon: without it, EGLFS drops every key press.

### Next (not started)
Pi hardware checks above → volume knob hardware (GPIO encoder overlay if not USB) →
CAN/OBD → read-only rootfs and ignition-sense shutdown.

## Testing in QEMU (no Pi needed)

```bash
sudo apt install qemu-system-arm qemu-system-gui   # once, on the host
./scripts/build.sh --qemu          # ozark-image for qemuarm64 (add --base for the console image)
./scripts/run-qemu.sh              # window = screen, terminal = serial console
ssh -p 2222 root@localhost         # while it's running
```

The emulator checks systemd, the splash, services, fonts and the Qt app
(mouse clicks stand in for touch). It does not check anything Pi-specific:
firmware and `config.txt`, `cmdline.txt`, the vc4 DRM rule, Wi-Fi/Bluetooth.
If the window stays black, try `./scripts/run-qemu.sh --no-gl`.

## Debugging on the Pi

### Wireless Android Auto

The Pi's Wi-Fi runs a hotspot (`ozark-hotspot`) that phones join for wireless
Android Auto: pair the phone over Bluetooth and Dash sends it the network
details. Each unit makes its own name (`TrailCommand-XXXX`) and key on first
boot, in `/etc/ozark/hotspot.conf`. Change `COUNTRY` there to match where the
unit is used (it decides the legal channels), and `CHANNEL` to a 2.4 GHz one
(1-11) if the 5 GHz default (36) won't come up. Then reboot.

**Dual band:** the built-in radio serves 5 GHz. Plug in a USB Wi-Fi adapter
that supports AP mode (MediaTek MT7610U, MT7612U and MT7921AU, and Ralink
chips, have firmware in the image) and it serves the same network on 2.4 GHz
for devices that can't do 5 GHz, such as WLED controllers. Both radios share
the `ozarkap` bridge, so they share one address and DHCP. `IFACE2` picks the
adapter (`auto`, a name, or `none` to turn it off) and `CHANNEL2` its channel
(empty: 6, or 36 if the main radio is moved to 2.4 GHz). Settings → Network
shows which bands are up.

**Joining Wi-Fi:** on the Orange Pi 3B, the RTL8822CE card in the M.2 slot
joins Wi-Fi networks (home, a phone's hotspot) for internet while the onboard
radio keeps the Android Auto hotspot: Settings → Network → Wi-Fi finds,
joins and forgets them, and the radio rejoins saved ones by itself, ahead of
LTE. Which radio does what is in `/usr/share/ozark/wifi-radios`; the client
is `ozark-wifi.service` (wpa_supplicant), its networks in
`/etc/ozark/wpa_supplicant.conf`.

```bash
systemctl status ozark-hotspot      # access point (hostapd), built-in radio
systemctl status 'ozark-hotspot-radio@*'   # the USB adapter's access point
networkctl status ozarkap           # hotspot bridge: 10.42.0.1, DHCP for the phone
journalctl -u opendash -b | grep -i bluetoothserver   # the phone handshake
```

### Boot logs on the SD card

Every boot's full system log is saved as plain text on the SD card's
**OZARKLOGS** partition, so a Pi that won't come up can still be diagnosed:
put the card in any PC and open `boot-NNNN.log` (`latest.txt` names the
newest; the last 20 boots are kept). On the Pi the same files are in `/logs`.
Writes are flushed every 5 s, so a power cut loses at most the last few
seconds. The Pi has no clock battery, so trust the boot number over the
timestamps until it has had network time.

Not captured: a hang before the root filesystem mounts, or a kernel panic.
Use the serial console (dev images) for those.

```bash
journalctl -u hello-ozark -b           # app output and Qt errors
systemctl status psplash-start          # splash service
ls -l /dev/dri/                         # expect card0, card1, ozark-display -> cardN
cat /boot/config.txt /boot/a/cmdline.txt  # firmware settings (b/ when slot B runs)
```

For verbose Qt display logs, uncomment `QT_LOGGING_RULES` and
`QT_QPA_EGLFS_DEBUG` in `/etc/default/ozark-display` and restart the service.

## Software updates

Settings → Update installs a new version of the whole system, from a USB
drive or online, with [SWUpdate](https://swupdate.org). The radio keeps
working while it installs, and after a restart it runs the new version with
every setting, paired phone and music file kept. If the new version doesn't
start properly, the radio goes back to the old one by itself.

**How it works.** The SD card has two system slots, A and B
(`meta-ozark/classes/ozark-slots.bbclass`):

| Partition | What's on it |
|---|---|
| 1 `boot` | Pi firmware; each slot's kernel, device trees, overlays, `cmdline.txt` and `config.txt` in `a/` and `b/` |
| 2 `root` | System slot A (2.5 GB) |
| 3 `rootb` | System slot B (2.5 GB), empty until the first update |
| 4 `OZARKLOGS` | Boot logs (see below) |
| 5 `ozarkdata` | Settings, pairings and Dash's files: kept across updates. Grows to fill the card on first boot. |

The whole layout fits an 8 GB card. `/boot/config.txt` picks the running
slot with `os_prefix=a/`. An update (`.swu`) goes into the other slot:
the root filesystem, then that system's boot files. The radio then restarts
with the firmware's *tryboot*, which starts the new slot (`tryboot.txt`)
for that one boot only. Once Dash has run for 30 seconds, `ozark-update`
writes the new slot into `config.txt` and the update is done. If it doesn't
get there (Dash keeps crashing, the kernel panics, the system hangs and the
watchdog resets it, or the power goes), the next start is the old system.

`ozark-data` keeps `/etc/ozark`, `/etc/systemd/network`, `/root` (Dash and
OpenAuto settings), `/var/lib/bluetooth`, `/var/lib/ozark-lightd` and the
clock on the data partition (overlayfs). Files the system ships in those
folders still come from the new version unless they were changed on the radio.

- **ozark-image**: systemd, Qt 5 on EGLFS/KMS (no X11 or Wayland), PipeWire and BlueZ.
- **Boot**: psplash with the Ozark splash and a quiet kernel command line. Display modules load
  early so the splash appears fast, and a udev fix keeps psplash on fb0.
- **Display**: `vc4-kms-dsi-waveshare-panel,8_0_inch` overlay by default. The `ili210x` touch
  driver is blacklisted, and `QT_FONT_DPI=180` pins text size because the panel reports a 7" size.
- **ozark-hotspot**: hostapd and systemd-networkd DHCP, with a per-unit SSID and passphrase.
  Wireless Android Auto uses it. The built-in radio serves 5 GHz; a USB adapter, when plugged
  in, serves 2.4 GHz on the same bridged network (`ozarkap`).
- **ozark-network**: the `ozark-net` CLI behind Settings → Network, `ozark-lte` (ModemManager),
  and NAT internet sharing.
- **ozark-audio / ozark-eq10**: PipeWire setup and a 10-band equalizer.
- **ozark-lightd**: owns the link to the lighting controller, keeps each zone's look, analyses
  music for sync, and serves D-Bus to the lighting plugins ([lighting/](lighting/)). For WLED it
  maps patterns to WLED effects and streams audio sync packets (network), or draws every LED
  itself and streams Adalight frames (USB).
- **Software updates** (SWUpdate): two system slots on the SD card. `ozark-update` installs a
  signed `.swu` into the slot that isn't running, and the Pi boots it once with the firmware's
  tryboot. It's kept once Dash has run for 30 s, otherwise the old system comes back.
  `ozark-data` keeps settings, pairings and Dash's files on a data partition across updates.
  `ozark-swu` builds the update and `scripts/make-release.sh` writes the feed radios check.
- **ozark-logs**: keeps logs on an `OZARKLOGS` partition on the SD card, so you can read them on a PC.
- **TrailCommand plugin**: a Dash launcher plugin (the Accessories page) for the TrailCommand hub
  ([opendash-trailcommand/](opendash-trailcommand/)).
- **ozark-vehicled**: OBD-II over an ELM327 or CAN, trouble codes, Bluetooth LE tire sensors and
  the headlight input, on D-Bus for Dash's Vehicle page, forwarded to the TrailCommand hub
  ([vehicle/](vehicle/)).
- **ozark-modulesd**: finds the ESP32 boards on USB and on the hotspot (ArduinoOTA, mDNS) and
  updates them with the bundled firmware: esptool over USB (the service using the port is
  stopped meanwhile), or ArduinoOTA over Wi-Fi ([modules/](modules/)).
- **ozark-remoted**: the phone app's way in, over a WebSocket on the hotspot or a Bluetooth LE
  GATT service, with pairing by on-screen code; it drives Dash, the lights, the vehicle service
  and the network and update tools ([remote/](remote/)).

**Making a release.**

- [OpenDash (Dash)](https://github.com/openDsh/dash), [OpenAuto](https://github.com/openDsh/openauto)
  and [aasdk](https://github.com/openDsh/aasdk) are GPL-3.0. The patches in this repo modify them
  and are under the same license.
- [esptool](https://github.com/espressif/esptool) is GPL-2.0-or-later. Ozark OS installs it
  unchanged and runs it as a separate program.
- [Barlow Condensed](https://github.com/jpt/barlow) is under the SIL Open Font License 1.1.
- Yocto Project / OpenEmbedded layers keep their own licenses.
- Ozark Mountain Technologies branding © Ozark Mountain Technologies.
