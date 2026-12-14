SUMMARY = "RNNoise noise suppression for voice, as a LADSPA plugin"
DESCRIPTION = "werman's noise-suppression-for-voice: Xiph's RNNoise (a small \
recurrent neural network trained on speech) as a LADSPA plugin \
(noise_suppressor_mono). Ozark OS runs it on the mic during phone calls, after \
echo cancelling (ozark-audio). Only the LADSPA plugin is built: no JUCE, no \
tests, nothing fetched at build time."
HOMEPAGE = "https://github.com/werman/noise-suppression-for-voice"
SECTION = "multimedia"
LICENSE = "GPL-3.0-only & BSD-3-Clause"
LIC_FILES_CHKSUM = " \
    file://LICENSE;md5=d32239bcb673463ab874e80d47fae504 \
    file://external/rnnoise/COPYING;md5=74ee2058806ba1f870caa141c2c98260 \
"

SRC_URI = "git://github.com/werman/noise-suppression-for-voice.git;protocol=https;branch=master"
# v1.22
SRCREV = "0b8c03b368ca609247a0cb65b0c8eb651759dd69"
S = "${WORKDIR}/git"

inherit cmake

EXTRA_OECMAKE = " \
    -DBUILD_LADSPA_PLUGIN=ON \
    -DBUILD_VST_PLUGIN=OFF -DBUILD_VST3_PLUGIN=OFF -DBUILD_LV2_PLUGIN=OFF \
    -DBUILD_AU_PLUGIN=OFF -DBUILD_AUV3_PLUGIN=OFF \
    -DBUILD_TESTS=OFF -DBUILD_RTCD=OFF -DBUILD_FOR_RELEASE=OFF \
"

FILES:${PN} = "${libdir}/ladspa"
# A plugin, not a library: no -dev split for it
FILES_SOLIBSDEV = ""
INSANE_SKIP:${PN} += "dev-so"
