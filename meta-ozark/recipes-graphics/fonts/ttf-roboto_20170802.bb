SUMMARY = "Roboto — the typeface of the Ozark Remote app and of Dash"
DESCRIPTION = "Roboto Regular, Medium and Bold, so Dash's text matches the phone \
app's. Vendored from the 2017-08-02 Roboto snapshot (github.com/google/roboto), \
the unhinted TTFs as packaged by Debian/Ubuntu fonts-roboto-unhinted."
HOMEPAGE = "https://github.com/googlefonts/roboto"
SECTION = "fonts"
LICENSE = "Apache-2.0"
LIC_FILES_CHKSUM = "file://LICENSE;md5=3b83ef96387f14655fc854ddc3c6bd57"

SRC_URI = " \
    file://Roboto-Regular.ttf \
    file://Roboto-Medium.ttf \
    file://Roboto-Bold.ttf \
    file://LICENSE \
"

S = "${WORKDIR}"

inherit allarch fontcache

do_install() {
    install -d ${D}${datadir}/fonts/truetype/roboto
    install -m 0644 ${S}/*.ttf ${D}${datadir}/fonts/truetype/roboto/
}

FILES:${PN} = "${datadir}/fonts"
