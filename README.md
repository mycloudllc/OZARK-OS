# TrailCommand Radio

A touchscreen car head unit built on a Raspberry Pi 4. It runs **Ozark OS**, a custom
Yocto (Scarthgap) Linux distribution. Ozark OS boots straight into a customised
[OpenDash (Dash)](https://github.com/openDsh/dash) with Android Auto, FM/AM radio,
Bluetooth and local music, OBD-II vehicle data, vehicle controls for the TrailCommand hub,
and RGB lighting, and can be controlled from a phone with the **Ozark Remote** app.

An **Orange Pi 3B** version is in development on the
[`orange-pi-3b`](https://github.com/mycloudllc/OZARK-OS/tree/orange-pi-3b) branch (see its
`ORANGE-PI.md`).

![Overview](docs/screenshots/overview.png)

## Download

Ready-made images are on the [Releases](https://github.com/mycloudllc/OZARK-OS/releases) page:

| File | |
|---|---|
| `ozark-os-trailcommand-<version>.img.xz` | Raspberry Pi 4: unpack and write to an SD card (8 GB or larger), e.g. with Raspberry Pi Imager or balenaEtcher, which unpack `.xz` themselves |
| `ozark-os-orangepi3b-<version>.img.xz` | Orange Pi 3B v2.1 (development) |
| `*.swu` | The same version as a software update: copy to a USB drive and install from Settings > Update, keeping your settings |
| `ozark-remote-<version>.apk` | The Ozark Remote phone app for Android ([remote/](remote/)) |

Release images have no SSH or serial login. To debug, build a dev image yourself (below).

## Features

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
  recipes-multimedia/   ozark-audio (PulseAudio), ozark-eq10 (equalizer)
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

## Building and flashing

You need an x86-64 Linux PC (or WSL2) with Docker or Podman and about 100 GB of disk.
Everything else runs in the kas container. The first build takes a few hours; later
builds take minutes.

```bash
git init && git add -A && git commit -m "initial"   # kas finds meta-ozark through git
./scripts/build.sh                 # Ozark OS with Dash, TrailCommand and lighting
./scripts/flash.sh /dev/sdX        # write the image to an SD card
./scripts/make-release.sh          # an update for Settings > Update (.swu + feed), by hand
```

The first build makes the key that signs updates, in `keys/` (not in git). **Back it up**: radios
only install updates signed with the key their image was built with.

See **[docs/BUILDING.md](docs/BUILDING.md)** for options (`--rpi7`, `--release`,
`--mirrors`), QEMU testing, software updates and releases, debugging over SSH and serial, and
iterating without reflashing.
For the lighting firmware, see [lighting/README.md](lighting/README.md).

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
| 0001 | Cross-compile fixes for Yocto |
| 0002 | Power off and reboot through systemd, without sudo |
| 0003 | Full-screen splash that hands off from the boot splash |
| 0004 | Cursor hides automatically |
| 0005 | Head unit controls: reboot only |
| 0006 | Android Auto quick view: next turn and now playing in the control bar |
| 0007 | On-screen display for volume and Bluetooth connections |
| 0008 | Phone page: pair, connect and forget phones |
| 0009 | Equalizer tab |
| 0010 | Volume changes don't block the UI |
| 0011 | Settings → Lighting: controller port and strip setup |
| 0012 | Only the nav rail and control bar scale; status bar removed |
| 0013 | Side-bar-only scale, Yes/No restart prompt, Phone moved into Settings |
| 0014 | Settings → Network: hotspot, Ethernet, LTE and internet sharing |
| 0015 | Tab spacing, dark-mode OSD, theme colour wheel |
| 0016 | Restart only from Settings; Material-style scrollbars |
| 0017 | Colour pop-up margins |
| 0018 | Controls scale with DPI; no pointer during the splash |
| 0019 | Android Auto turn arrow (no black square) |
| 0020 | Touchscreen support for plugins: on-screen keyboard for any text box, dialogs sized to fit, input styles |
| 0021 | Radio: AM/FM switch, six presets per band, settings gear at the top right |
| 0022 | About page: Ozark Mountain Technologies branding, OS version, OpenDash credit |
| 0023 | New Bluetooth and Local players: album art, progress, folder browser, cover art from tags |
| 0024 | Settings → Network: show the hotspot's bands (5 GHz + 2.4 GHz) |
| 0025 | Settings → Lighting: WLED controllers (network, USB, Adalight), find on the network, zone → segment |
| 0026 | Settings → Update: install software updates online or from USB, with progress and restart |
| 0027 | Bluetooth player: follow the phone's track and play/pause (it only updated when the device changed) |

### OpenAuto

| # | Change |
|---|---|
| 0001 | Cross-compile fixes |
| 0002 | Wireless Android Auto: advertise the hotspot's address; the interface is configurable |
| 0003 | Defaults: 1080p, 300 DPI, reconnect to the last phone |
| 0004 | Crop the projection on the GPU instead of with `videocrop` (fixes green and gray bars) |
| 0005 | Right-hand drive by default |
| 0006 | Microphone: only open one that exists (fixes a freeze, then out-of-memory, when tapping the mic) |
| 0007 | Wireless Android Auto: phones no longer stick on "Connecting to Android Auto" (handshake framing, one socket per phone, a reconnecting phone replaces its stale session) |

## Ozark OS components

Beyond Dash, the layer adds:

- **ozark-image**: systemd, Qt 5 on EGLFS/KMS (no X11 or Wayland), PulseAudio and BlueZ.
- **Boot**: psplash with the Ozark splash and a quiet kernel command line. Display modules load
  early so the splash appears fast, and a udev fix keeps psplash on fb0.
- **Display**: `vc4-kms-dsi-waveshare-panel,8_0_inch` overlay by default. The `ili210x` touch
  driver is blacklisted, and `QT_FONT_DPI=180` pins text size because the panel reports a 7" size.
- **ozark-hotspot**: hostapd and systemd-networkd DHCP, with a per-unit SSID and passphrase.
  Wireless Android Auto uses it. The built-in radio serves 5 GHz; a USB adapter, when plugged
  in, serves 2.4 GHz on the same bridged network (`ozarkap`).
- **ozark-network**: the `ozark-net` CLI behind Settings → Network, `ozark-lte` (ModemManager),
  and NAT internet sharing.
- **ozark-audio / ozark-eq10**: PulseAudio setup and a 10-band equalizer.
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

## Credits and licenses

- [OpenDash (Dash)](https://github.com/openDsh/dash), [OpenAuto](https://github.com/openDsh/openauto)
  and [aasdk](https://github.com/openDsh/aasdk) are GPL-3.0. The patches in this repo modify them
  and are under the same license.
- [esptool](https://github.com/espressif/esptool) is GPL-2.0-or-later. Ozark OS installs it
  unchanged and runs it as a separate program.
- [Barlow Condensed](https://github.com/jpt/barlow) is under the SIL Open Font License 1.1.
- Yocto Project / OpenEmbedded layers keep their own licenses.
- Ozark Mountain Technologies branding © Ozark Mountain Technologies.
