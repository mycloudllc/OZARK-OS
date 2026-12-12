# Modules

The ESP32 boards connected to the radio are its *modules*: the lighting controller, the OBD
reader, or any other ESP32 board on USB or on the radio's Wi-Fi. Each version of Ozark OS
carries firmware for them. **Settings → Update → Modules** lists the boards it finds, shows
the firmware each one runs, and offers an update when the bundled version is newer.

```
daemon/     ozark-modulesd: finds the boards and writes their firmware (D-Bus org.ozark.Modules1)
firmware/   The bundled firmware: one folder per module, a manifest.json and its images
```

## How a board is found

- **USB**: any serial port from an ESP32 or its USB bridge (Espressif's own USB, Silicon Labs
  CP210x, WCH CH34x, FTDI). A board that `ozark-lightd` uses is the lighting controller, and its
  version comes from the lighting service. A board that `ozark-vehicled` uses for OBD is the OBD
  reader. Any other board is listed as "ESP32 board".
- **Wi-Fi**: boards running ArduinoOTA, which advertise `_arduino._tcp` over mDNS. A board's
  name matches a module when it starts with the manifest's `mdns` prefix. For a board that mDNS
  doesn't find, use **add by address**.

A board the radio doesn't recognise gets a firmware picker. Only put firmware on a board it's
written for: the radio can't tell what a board is for, and the update replaces whatever it runs.

## How a board is updated

- **USB**: `esptool` (`python3 -m esptool`, from `python3-esptool` in the image) writes the full
  image (bootloader, partitions and app) at 460800 baud. The board resets into its bootloader by
  itself (DTR/RTS). The service holding the port (`ozark-lightd` or `ozark-vehicled`) is stopped
  while the firmware is written, then started again.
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
`<id>-<version>.bin` with `esptool merge_bin`, copies the app alone as `<id>-<version>-app.bin`,
and writes `manifest.json`. The version is the project's `FW_VERSION` build flag. The board
should report that same string, so the radio can compare it with the bundle:

- the lighting controller: in `GetStatus` (`firmware`)
- the OBD reader: in its reply to `ATI`, after "Ozark" (`ELM327 v1.5 Ozark OBD 1.2.0`).
  `ozark-vehicled` passes the reply on. A plain ELM327 shows as "unknown", since its "v1.5"
  belongs to the chip, not the board.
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
  "version": "3.1.0",
  "chip": "esp32",
  "flash": [{ "offset": "0x0", "file": "lighting-3.1.0.bin" }],
  "ota": "lighting-3.1.0-app.bin",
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
| `List()` | `aa{sv}`: `id`, `name`, `transport` (`usb`/`wifi`), `location`, `firmware`, `kind` (the matching bundle's id), `update` (a newer bundled version, or empty), `busy`, `percent`, `stage`, `message` |
| `Firmware()` | `aa{sv}`: the bundles, with `id`, `name`, `version`, `chip`, `usb`, `wifi` (which images it has) |
| `Scan()` | Looks for boards again |
| `AddAddress(s address)` | Adds a Wi-Fi board by address (`host` or `host:port`) |
| `Update(s id, s firmware)` | Writes the module's own bundle (`firmware` empty), or the named bundle |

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
