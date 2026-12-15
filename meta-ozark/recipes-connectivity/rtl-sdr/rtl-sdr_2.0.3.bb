SUMMARY = "Osmocom rtl-sdr: RTL2832U USB TV dongles as software-defined radios"
DESCRIPTION = "The librtlsdr library and its tools (rtl_fm, rtl_test, ...). Ozark OS's \
FM radio (rtl-fm-streamer, Dash's RTL-SDR radio plugin) receives through it. The \
kernel's DVB-T driver for these dongles is kept off them (modprobe blacklist, and \
librtlsdr detaches it if it's loaded anyway)."
HOMEPAGE = "https://osmocom.org/projects/rtl-sdr/wiki"
SECTION = "libs"
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://COPYING;md5=751419260aa954499f7abaabaa882bbe"

SRC_URI = " \
    git://github.com/osmocom/rtl-sdr.git;protocol=https;branch=master \
    file://ozark-rtl-sdr-blacklist.conf \
"
# v2.0.3
SRCREV = "797f8143266d983c56d8f35d2d442527529dd8a5"
S = "${WORKDIR}/git"

DEPENDS = "libusb1"

inherit cmake pkgconfig

EXTRA_OECMAKE = "-DDETACH_KERNEL_DRIVER=ON -DINSTALL_UDEV_RULES=OFF"

do_install:append() {
    install -D -m 0644 ${WORKDIR}/ozark-rtl-sdr-blacklist.conf \
        ${D}${sysconfdir}/modprobe.d/ozark-rtl-sdr-blacklist.conf
    # No static library in the image
    rm -f ${D}${libdir}/librtlsdr.a
}

FILES:${PN} += "${sysconfdir}/modprobe.d"
