SUMMARY = "HD Radio (NRSC-5) receiver for RTL-SDR dongles"
DESCRIPTION = "nrsc5 decodes HD Radio stations with an RTL-SDR dongle: the audio \
(written as WAV to stdout with -o -), the station's name, the song's title \
and artist, and the images it sends (--dump-aas-files). Dash's RTL-SDR radio \
plugin uses it for HD Radio, falling back to analog FM (rtl_fm_streamer). \
Its AAC (HDC) decoder is FAAD2 with nrsc5's patch, built in from source."
HOMEPAGE = "https://github.com/theori-io/nrsc5"
SECTION = "multimedia"
LICENSE = "GPL-3.0-or-later & GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://LICENSE;md5=51b35d652c070d136bf20244494be2d3 \
                    file://${WORKDIR}/faad2/COPYING;md5=381c8cbe277a7bc1ee2ae6083a04c958"

SRC_URI = "git://github.com/theori-io/nrsc5.git;protocol=https;branch=master \
           git://github.com/knik0/faad2.git;protocol=https;nobranch=1;name=faad2;destsuffix=faad2 \
           file://0001-CMake-FAAD2-from-a-source-tree-already-fetched.patch \
           "
SRCREV = "c88a859cb51822736993ec15de473b915a811c2d"
# FAAD2 2.11.2, the version nrsc5's HDC patch is for
SRCREV_faad2 = "673a22a3c7c33e96e2ff7aae7c4d2bc190dfbf92"
SRCREV_FORMAT = "default_faad2"
PV = "1.0+git"
S = "${WORKDIR}/git"

DEPENDS = "fftw rtl-sdr libusb1 libao"
# Its CMake insists on these (for the dependencies it can build itself,
# which aren't built here) and on patch (FAAD2's HDC patch); found among the
# native tools
DEPENDS += "autoconf-native automake-native libtool-native patch-native"

inherit cmake pkgconfig

# FAAD2 is built (and patched) by nrsc5's CMake as an external project:
# from the checkout above, cross-compiled with this build's toolchain
EXTRA_OECMAKE = "-DUSE_NEON=ON \
                 -DUSE_SYSTEM_FFTW=ON -DUSE_SYSTEM_RTLSDR=ON -DUSE_SYSTEM_LIBUSB=ON -DUSE_SYSTEM_LIBAO=ON \
                 -DFAAD2_SOURCE=${WORKDIR}/faad2 \
                 -DFAAD2_CMAKE_ARGS=-DCMAKE_TOOLCHAIN_FILE=${WORKDIR}/toolchain.cmake \
                 "

# Only the nrsc5 command is used (it links the library statically): the
# library and its header aren't installed (libnrsc5.so has no version,
# which packaging rejects)
do_install:append() {
    rm -f ${D}${libdir}/libnrsc5.so ${D}${libdir}/libnrsc5_static.a ${D}${includedir}/nrsc5.h
    rmdir --ignore-fail-on-non-empty ${D}${libdir} ${D}${includedir} 2>/dev/null || true
}
