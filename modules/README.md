# Modules

The ESP32 boards connected to the radio are its *modules*: the lighting controller and the OBD
reader, on USB or on the radio's Wi-Fi. Each version of Ozark OS carries their firmware.
**Settings → Update → Modules** lists the modules it recognises, shows the firmware each one
runs, and offers an update when the bundled version is newer. Each module is only ever written
with its own firmware, and a board that isn't recognised as one of them isn't listed: a new kind
of board shows up once Ozark OS carries a module (`firmware/<id>/manifest.json`) for it.

```
daemon/     ozark-modulesd: finds the boards and writes their firmware (D-Bus org.ozark.Modules1)
firmware/   The bundled firmware: one folder per module, a manifest.json and its images
```

## How a board is found

A board is recognised by what it reports about itself, never by its USB chip or board type:

- **USB**: a serial port from an ESP32 or its USB bridge (Espressif's own USB, Silicon Labs
  CP210x, WCH CH34x, FTDI). The board `ozark-lightd` talks to is the lighting controller once it
  has answered with its firmware version (`READY fw=…`). The board `ozark-vehicled` uses for
  OBD is the OBD reader when its `ATI` reply names Ozark. Any other board (a plain ELM327, a
  blank or unknown ESP32) isn't listed.
- **Wi-Fi**: boards running ArduinoOTA, which advertise `_arduino._tcp` over mDNS, when the
  name starts with a manifest's `mdns` prefix (the name the module's firmware gives itself).

So a board can't be given firmware that isn't for it, and the radio can't put its firmware on a
board that's blank: write a new or wiped board once from a PC (`esptool` and the bundle's
`<id>-<version>.bin`, or `pio run -t upload`); the radio takes it from there.

## How a board is updated

- **USB**: `esptool` (`python3 -m esptool`, from `python3-esptool` in the image) writes the
  bootloader, the partition table, `boot_app0` and the app, each at its own offset, at 460800
  baud. What lies between them is left alone, so the board keeps its settings in NVS (the
  lighting controller's pins, LED counts and looks); the merged image would fill the gaps and
  erase them. The board resets into its bootloader by itself (DTR/RTS). The service holding the
  port (`ozark-lightd` or `ozark-vehicled`) is stopped while the firmware is written, then started
  again.
- **Wi-Fi**: the ArduinoOTA protocol (`espota`), sending the app image only. The board needs
  ArduinoOTA running and an OTA partition layout. If it has an OTA password, put it in the
  manifest.

The radio never joins a board's own Wi-Fi network. Boards have to join the radio's hotspot.

## Bundling firmware

`scripts/build-module-firmware.sh` builds a PlatformIO project and writes its folder under
`firmware/`:

```sh
# The lighting controller (the default)
scripts/build-module-firmware.sh

# Another board: its PlatformIO project, an id, a name and how to recognise it
scripts/build-module-firmware.sh ../obd-reader obd "OBD reader" '{"service": "vehicle", "mdns": "ozark-obd"}'
```

It runs `pio run`, merges the bootloader, partition table and app into
`<id>-<version>.bin` with `esptool merge_bin` (for a PC, on a new or wiped board), copies each
part as `<id>-<version>-<part>.bin` (the app as `<id>-<version>-app.bin`), and writes
`manifest.json`, whose `flash` list is the parts at their offsets (what the radio writes). The version is the project's `FW_VERSION` build flag. The board
should report that same string, so the radio can compare it with the bundle:

- the lighting controller: in `GetStatus` (`firmware`)
- the OBD reader: in its reply to `ATI`, after "Ozark" (`ELM327 v1.5 Ozark OBD 1.2.0`).
  `ozark-vehicled` passes the reply on. A plain ELM327 isn't listed: its "v1.5" belongs to the
  chip, and it isn't a module.
- a Wi-Fi board: in its mDNS TXT record as `fw=<version>`

`ozark-modulesd`'s recipe installs every `firmware/*/` that has a manifest into
`/usr/share/ozark/modules/`. The `.bin` files aren't kept in git: release builds on GitHub make
them first (and stop if one is missing); for a build by hand, run the script before building the
image. A manifest without its images is listed, but no update is offered.

### manifest.json

```json
{
  "id": "lighting",
  "name": "Lighting controller",
  "version": "3.2.0",
  "chip": "esp32",
  "flash": [
    { "offset": "0x1000", "file": "lighting-3.2.0-bootloader.bin" },
    { "offset": "0x8000", "file": "lighting-3.2.0-partitions.bin" },
    { "offset": "0xe000", "file": "lighting-3.2.0-boot_app0.bin" },
    { "offset": "0x10000", "file": "lighting-3.2.0-app.bin" }
  ],
  "ota": "lighting-3.2.0-app.bin",
  "password": "",
  "match": { "service": "lighting" }
}
```

| Key | Meaning |
|---|---|
| `chip` | esptool's `--chip`: `esp32`, `esp32s3`, `esp32c3`, `esp32c6`… |
| `flash` | What esptool writes over USB: offset and file, one or more |
| `ota` | The app image sent over Wi-Fi (leave it out for USB only) |
| `password` | ArduinoOTA password, if the firmware sets one |
| `match.service` | `lighting` or `vehicle`: the board that service uses on USB |
| `match.mdns` | Prefix of the board's mDNS name on Wi-Fi |
| `match.board` | Or: the `board` value in its mDNS TXT record |

## D-Bus: org.ozark.Modules1

System bus, object `/org/ozark/Modules1`.

| Method | Returns |
|---|---|
| `List()` | `aa{sv}`: the recognised modules only: `id`, `name`, `transport` (`usb`/`wifi`), `location`, `firmware`, `kind` (its bundle's id), `update` (a newer bundled version, or empty), `busy`, `percent`, `stage`, `message` |
| `Firmware()` | `aa{sv}`: the bundles, with `id`, `name`, `version`, `chip`, `usb`, `wifi` (which images it has) |
| `Scan()` | Looks for boards again |
| `Update(s id, s firmware)` | Writes the module's own bundle (`firmware` empty or its `kind`); any other is refused |

| Signal | |
|---|---|
| `Changed()` | The list changed |
| `Progress(s id, i percent, s stage)` | While a module is being written |
| `Finished(s id, b ok, s message)` | Done: `message` says what went wrong |

## Testing without hardware

```sh
OZARK_SESSION_BUS=1 \
OZARK_MODULES_DIR=/path/to/bundles \
OZARK_TEST_USB=/path/to/any/file \
OZARK_ESPTOOL="python3 fake_esptool.py" \
ozark-modulesd
```

- `OZARK_TEST_USB` adds a fake lighting controller at firmware 3.0.0 on that path.
- `OZARK_ESPTOOL` replaces the esptool command.
- `OZARK_SESSION_BUS` serves on the session bus.
