SUMMARY = "Ozark module updates: the ESP32 boards connected to the head unit"
DESCRIPTION = "ozark-modulesd finds ESP32 modules on USB (the lighting controller, \
the OBD reader, any ESP32 board) and on Wi-Fi (boards running ArduinoOTA), and \
updates them with the firmware bundled here, from Dash's Settings > Update. \
Source: modules/daemon/ in this repository; the firmware comes from \
modules/firmware/ (scripts/build-module-firmware.sh)."
# Ozark's own code: replace with the project's license when it has one
LICENSE = "CLOSED"

FILESEXTRAPATHS:prepend := "${THISDIR}/../../..:"
SRC_URI = "file://modules"
S = "${WORKDIR}/modules/daemon"

# Unpack modules/ fresh: firmware removed from it must not linger from an earlier build
do_unpack[cleandirs] += "${WORKDIR}/modules"

DEPENDS = "qtbase qtserialport"

inherit cmake_qt5 systemd

do_install:append() {
    install -d ${D}${systemd_system_unitdir} ${D}${datadir}/dbus-1/system.d
    install -m 0644 ${S}/ozark-modulesd.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${S}/org.ozark.Modules1.conf ${D}${datadir}/dbus-1/system.d/

    # The bundled firmware: each module's manifest.json and the images it names
    # (a module without its images is still listed, with no update offered)
    for dir in ${WORKDIR}/modules/firmware/*/; do
        [ -f "$dir/manifest.json" ] || continue
        id=$(basename "$dir")
        install -d ${D}${datadir}/ozark/modules/$id
        install -m 0644 "$dir"/manifest.json ${D}${datadir}/ozark/modules/$id/
        for image in "$dir"/*.bin; do
            # (no images: the glob stays as written; an "if" so that isn't an error)
            if [ -f "$image" ]; then
                install -m 0644 "$image" ${D}${datadir}/ozark/modules/$id/
            fi
        done
    done
}

SYSTEMD_SERVICE:${PN} = "ozark-modulesd.service"
SYSTEMD_AUTO_ENABLE = "enable"

FILES:${PN} += "${datadir}/dbus-1/system.d ${datadir}/ozark/modules"

RDEPENDS:${PN} = "python3-esptool"
