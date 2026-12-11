SUMMARY = "Espressif's tool for flashing ESP32 and ESP8266 chips"
DESCRIPTION = "esptool talks to an ESP32's ROM bootloader over its serial port: \
ozark-modulesd uses it to update ESP32 modules on USB (the lighting controller, \
the OBD reader). Run as python3 -m esptool."
HOMEPAGE = "https://github.com/espressif/esptool"
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=b234ee4d69f5fce4486a80fdaf4a4263"

SRC_URI[sha256sum] = "01454e69e1ef3601215db83ff2cb1fc79ece67d24b0e5d43d451b410447c4893"

inherit pypi setuptools3

# esptool itself needs only pyserial and intelhex (and the standard library).
# espefuse and espsecure, in the same package, would also need bitstring,
# cryptography, ecdsa and reedsolo; Ozark OS doesn't use them, so they're left out.
RDEPENDS:${PN} = " \
    python3-modules \
    python3-pyserial \
    python3-intelhex \
"
