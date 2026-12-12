#!/bin/bash
# Builds a module's ESP32 firmware with PlatformIO and puts it where the
# Ozark OS image picks it up (modules/firmware/<id>/, installed to
# /usr/share/ozark/modules/<id>/ by the ozark-modulesd recipe), so Settings >
# Update on the radio can update the module. Run it before building the image.
#
#   scripts/build-module-firmware.sh                          the lighting controller
#   scripts/build-module-firmware.sh <project> <id> "<name>" [match]
#
# <project>: a PlatformIO project (platformio.ini; the first [env:...] is built)
# <id>:      a short name for it, e.g. obd-reader
# match:     how the radio recognises the board, as JSON, e.g.
#            '{"service": "vehicle"}'  the board ozark-vehicled talks to (USB)
#            '{"service": "lighting"}' the board ozark-lightd talks to (USB)
#            '{"mdns": "ozark-obd"}'   a Wi-Fi board whose ArduinoOTA hostname starts so
# The version comes from -DFW_VERSION in platformio.ini (or VERSION=... before the command).
# Needs PlatformIO (pip install platformio).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
PROJECT=${1:-$ROOT/lighting/firmware}
ID=${2:-lighting}
NAME=${3:-Lighting controller}
MATCH=${4:-'{"service": "lighting"}'}
OUT=$ROOT/modules/firmware/$ID

ENV=$(sed -n 's/^\[env:\(.*\)\]/\1/p' "$PROJECT/platformio.ini" | head -1)
[ -n "$ENV" ] || { echo "No [env:...] in $PROJECT/platformio.ini" >&2; exit 1; }
VERSION=${VERSION:-$(sed -n 's/.*-DFW_VERSION=\\"\([^\\]*\)\\".*/\1/p' "$PROJECT/platformio.ini" | head -1)}
[ -n "$VERSION" ] || { echo "No version: set VERSION=... or -DFW_VERSION in platformio.ini" >&2; exit 1; }

echo "Building $NAME $VERSION ($PROJECT, env $ENV)"
pio run -d "$PROJECT" -e "$ENV"

# Where PlatformIO puts the bootloader, partition table and app (and their
# offsets), and the board's chip for esptool
META=$(mktemp)
BOARDS=$(mktemp)
trap 'rm -f "$META" "$BOARDS"' EXIT
pio project metadata -d "$PROJECT" -e "$ENV" --json-output > "$META"
pio boards --json-output > "$BOARDS"
BOARD=$(sed -n 's/^board *= *\(.*\)/\1/p' "$PROJECT/platformio.ini" | head -1)
read -r CHIP APP_OFFSET APP < <(python3 - "$META" "$BOARDS" "$ENV" "$BOARD" <<'PY'
import json, os, sys
m = json.load(open(sys.argv[1]))[sys.argv[3]]
mcu = next((b.get("mcu", "") for b in json.load(open(sys.argv[2])) if b.get("id") == sys.argv[4]), "") or "esp32"
# prog_path is the ELF (firmware.elf); the flashable image is the .bin beside it
app = os.path.splitext(m["prog_path"])[0] + ".bin"
print(mcu.lower(), m.get("extra", {}).get("application_offset", "0x10000"), app)
PY
)
ARGS=$(python3 - "$META" "$ENV" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))[sys.argv[2]]
for image in m.get("extra", {}).get("flash_images", []):
    print(image["offset"], image["path"])
PY
)

# An ESP32 image starts with the byte 0xE9 (an ELF file starts with 0x7F "ELF")
is_esp_image() { [ "$(head -c1 "$1" | od -An -tx1 | tr -d ' ')" = "e9" ]; }
[ -f "$APP" ] || { echo "No app image at $APP" >&2; exit 1; }
is_esp_image "$APP" || { echo "$APP isn't an ESP32 image" >&2; exit 1; }

mkdir -p "$OUT"
rm -f "$OUT"/*.bin
FULL=$ID-$VERSION.bin
APPBIN=$ID-$VERSION-app.bin
# One image from 0x0 for esptool over USB; the app alone for ArduinoOTA over Wi-Fi
python3 -m esptool --chip "$CHIP" merge_bin -o "$OUT/$FULL" $ARGS "$APP_OFFSET" "$APP"
cp "$APP" "$OUT/$APPBIN"
# The merged image: the bootloader at its offset, the app at the app offset
offset_of() { printf '%d' "$1"; }
is_esp_image "$OUT/$APPBIN" || { echo "$OUT/$APPBIN isn't an ESP32 image" >&2; exit 1; }
if [ "$(dd if="$OUT/$FULL" bs=1 skip="$(offset_of "$APP_OFFSET")" count=1 2>/dev/null | od -An -tx1 | tr -d ' ')" != "e9" ]; then
    echo "$OUT/$FULL has no ESP32 app at $APP_OFFSET" >&2; exit 1
fi

cat > "$OUT/manifest.json" <<JSON
{
  "id": "$ID",
  "name": "$NAME",
  "version": "$VERSION",
  "chip": "$CHIP",
  "flash": [{"offset": "0x0", "file": "$FULL"}],
  "ota": "$APPBIN",
  "match": $MATCH
}
JSON
echo "Wrote $OUT: $FULL, $APPBIN, manifest.json"
