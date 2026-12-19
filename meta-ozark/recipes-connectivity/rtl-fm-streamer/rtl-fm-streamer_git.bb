SUMMARY = "FM stereo receiver for RTL-SDR dongles, streamed over HTTP"
DESCRIPTION = "Albrecht Lohofener's rtl_fm_streamer: demodulates FM (mono or stereo) \
from an RTL2832U dongle and serves it as a 48 kHz WAV stream over HTTP \
(http://host:port/FREQ_HZ/1 for stereo), retuned live over JSON-RPC \
(SetFrequency; patched with GetSignal and SetMute for seek, and GetRds for RDS). Dash's RTL-SDR radio plugin starts it and plays the stream."
HOMEPAGE = "https://github.com/AlbrechtL/rtl_fm_streamer"
SECTION = "multimedia"
LICENSE = "GPL-2.0-or-later"
LIC_FILES_CHKSUM = "file://COPYING;md5=751419260aa954499f7abaabaa882bbe"

SRC_URI = "git://github.com/AlbrechtL/rtl_fm_streamer.git;protocol=https;branch=master \
           file://0001-Seek-signal-and-mute-over-JSON-RPC.patch \
           file://0002-RDS-over-JSON-RPC.patch \
           file://0003-Noise-filter-and-live-tuner-gain.patch \
           "
SRCREV = "d216ea7eebfabb62e43731c3564c45fe85520e6a"
PV = "0.5+git"
S = "${WORKDIR}/git"

DEPENDS = "rtl-sdr libusb1 libev"

inherit cmake pkgconfig

RDEPENDS:${PN} = "rtl-sdr"
