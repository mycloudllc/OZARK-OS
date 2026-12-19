SUMMARY = "Software updates for Ozark OS (Settings > Update)"
DESCRIPTION = "ozark-update: installs signed updates (.swu, from ozark-swu) into \
the system slot that isn't running, with SWUpdate, then boots it once \
(Raspberry Pi tryboot) and keeps it only if it comes up. Updates come from a \
USB drive or an update feed on the web (a small JSON file)."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = " \
    file://ozark-update \
    file://ozark-update-helper.c \
    file://ozark-update-boot.service \
    file://ozark-update-check.service \
    file://ozark-update-check.timer \
    file://update.conf \
    file://10-ozark-watchdog.conf \
"
# The machine's: how it starts a slot, and the disk with the slots
# (OZARK_BOOTLOADER, OZARK_SLOT_DISK: distro conf, machine conf)
PACKAGE_ARCH = "${MACHINE_ARCH}"
S = "${WORKDIR}"

DEPENDS = "swupdate json-c"

inherit systemd

# The update feed a new unit checks: a JSON file (scripts/make-release.sh
# writes it). By default the newest GitHub Release of this repository, which
# .github/workflows/release.yml publishes for each version tag (pre-releases,
# tagged v1.2.3-rc1 and so on, are never "latest", so radios skip them).
# Settings > Update can change it; set it to "" in local.conf for none.
# Each board has its own feed in the releases (scripts/make-release.sh); the
# Pi 4's keeps the name it had before there were two boards
OZARK_UPDATE_FEED_NAME ?= "ozark-update-${MACHINE}.json"
OZARK_UPDATE_FEED_NAME:raspberrypi4-64 = "ozark-update.json"
OZARK_UPDATE_FEED ?= "https://github.com/mycloudllc/OZARK-OS/releases/latest/download/${OZARK_UPDATE_FEED_NAME}"
# Settings > Update's channels: Stable is the feed above (the newest release
# from main); Beta the beta-channel release, which each build from the beta
# branch updates; Testing the testing-channel release, which every build
# updates (docs/RELEASING.md)
OZARK_UPDATE_BETA_FEED ?= "https://github.com/mycloudllc/OZARK-OS/releases/download/beta-channel/${OZARK_UPDATE_FEED_NAME}"
OZARK_UPDATE_TESTING_FEED ?= "https://github.com/mycloudllc/OZARK-OS/releases/download/testing-channel/${OZARK_UPDATE_FEED_NAME}"

# Public half of the update signing key (scripts/make-keys.sh)
OZARK_UPDATE_KEY ?= "${OZARK_KEYS_DIR}/swupdate-public.pem"
do_install[file-checksums] += "${OZARK_UPDATE_KEY}:True"

do_compile() {
    ${CC} ${CFLAGS} ${LDFLAGS} -o ozark-update-helper ozark-update-helper.c -lswupdate -ljson-c
}

do_install() {
    if [ ! -f "${OZARK_UPDATE_KEY}" ]; then
        bbfatal "No update signing key at ${OZARK_UPDATE_KEY}: run scripts/make-keys.sh"
    fi
    install -D -m 0755 ${S}/ozark-update ${D}${sbindir}/ozark-update
    install -D -m 0755 ${B}/ozark-update-helper ${D}${libexecdir}/ozark-update-helper
    install -D -m 0644 ${OZARK_UPDATE_KEY} ${D}${sysconfdir}/swupdate/public.pem

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${S}/ozark-update-boot.service ${S}/ozark-update-check.service \
        ${S}/ozark-update-check.timer ${D}${systemd_system_unitdir}/
    install -D -m 0644 ${S}/10-ozark-watchdog.conf ${D}${systemd_unitdir}/system.conf.d/10-ozark-watchdog.conf

    install -d ${D}${sysconfdir}/ozark
    sed -e 's|@FEED@|${OZARK_UPDATE_FEED}|' ${S}/update.conf > ${D}${sysconfdir}/ozark/update.conf
    install -d ${D}${datadir}/ozark
    printf "STABLE_FEED='%s'\nBETA_FEED='%s'\nTESTING_FEED='%s'\n" \
        "${OZARK_UPDATE_FEED}" "${OZARK_UPDATE_BETA_FEED}" "${OZARK_UPDATE_TESTING_FEED}" \
        > ${D}${datadir}/ozark/update-channels

    # Which updates fit (sw-description's hardware-compatibility)
    echo "${MACHINE} 1.0" > ${D}${sysconfdir}/hwrevision

    # How this board starts a slot (ozark-update, the update's ozark-install.sh)
    printf "LOADER='%s'\nDISK='%s'\n" "${OZARK_BOOTLOADER}" "${OZARK_SLOT_DISK}" > ${D}${sysconfdir}/ozark/slots.conf
}

# /boot: the boot partition, mounted only while it's used (installing,
# committing an update), so a power cut can't catch it mid-write.
# fstab belongs to base-files, so add the line at rootfs time.
pkg_postinst:${PN}() {
    grep -q '^LABEL=boot ' $D${sysconfdir}/fstab || \
        echo "LABEL=boot /boot vfat noauto,x-systemd.automount,x-systemd.idle-timeout=30,noatime,flush,umask=0077,nofail 0 0" >> $D${sysconfdir}/fstab
}

SYSTEMD_SERVICE:${PN} = "ozark-update-boot.service ozark-update-check.timer"

FILES:${PN} += "${systemd_unitdir}/system.conf.d ${systemd_system_unitdir} ${libexecdir} ${datadir}/ozark/update-channels"
CONFFILES:${PN} = "${sysconfdir}/ozark/update.conf"

RDEPENDS:${PN} = " \
    swupdate \
    ozark-data \
    curl \
    ca-certificates \
    e2fsprogs-e2fsck \
    e2fsprogs-resize2fs \
"
