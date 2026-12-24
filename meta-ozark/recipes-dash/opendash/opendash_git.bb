SUMMARY = "OpenDash head unit UI with Android Auto and the Ozark plugins"
DESCRIPTION = "openDsh/dash: Qt head unit with Android Auto (OpenAuto), media, camera \
and vehicle pages. Built with the TrailCommand and Interior/Exterior Lighting \
launcher plugins (the Accessories page) from opendash-trailcommand/ and lighting/ \
in this repository, and started fullscreen at boot."
HOMEPAGE = "https://github.com/openDsh/dash"
LICENSE = "GPL-3.0-only"
LIC_FILES_CHKSUM = "file://LICENSE;md5=1ebbd3e34237af26da5dc08a4e440464"

# The TrailCommand plugin is used straight from opendash-trailcommand/ at the
# repo root, so there is one copy of it. Dash builds every folder under
# plugins/<type>/ as a plugin, so it is unpacked into plugins/launcher/.
FILESEXTRAPATHS:prepend := "${THISDIR}/../../../opendash-trailcommand/plugins/launcher:"
# Likewise the lighting plugins from lighting/ at the repo root (assembled in do_configure)
FILESEXTRAPATHS:prepend := "${THISDIR}/../../..:"
# Dash's splash reuses the boot splash logo, so the handover from psplash is seamless
FILESEXTRAPATHS:prepend := "${THISDIR}/../../recipes-core/psplash/files:"

SRC_URI = " \
    git://github.com/openDsh/dash.git;protocol=https;branch=develop \
    file://0001-Cross-compile-fixes-for-Yocto.patch \
    file://0002-Power-off-and-reboot-through-systemd-without-sudo.patch \
    file://0003-Optional-full-screen-splash-and-boot-splash-handoff.patch \
    file://0004-Optional-cursor-auto-hide.patch \
    file://0005-Head-unit-controls-reboot-only.patch \
    file://0006-Android-Auto-quick-view-next-turn-and-now-playing.patch \
    file://0007-On-screen-display-for-volume-and-Bluetooth-connectio.patch \
    file://0008-Phone-page-pair-connect-and-forget-phones.patch \
    file://0009-Equalizer-tab-on-the-Media-page.patch \
    file://0010-Set-the-volume-without-blocking-the-UI.patch \
    file://0011-Settings-Lighting-controller-port-override-and-strip.patch \
    file://0012-Layout-scale-only-the-nav-rail-and-control-bar-drop-.patch \
    file://0013-Side-bar-only-scale-Yes-No-restart-Phone-moves-to-Se.patch \
    file://0014-Settings-Network-hotspot-Ethernet-LTE-internet-shari.patch \
    file://0015-Tab-spacing-dark-mode-OSD-theme-colour-wheel.patch \
    file://0016-Restart-from-Settings-only-Material-style-scrollbars.patch \
    file://0017-Theme-colour-pop-up-margins-around-the-wheel-and-sli.patch \
    file://0018-Controls-scale-with-the-screen-DPI-no-pointer-during.patch \
    file://0019-AA-quick-view-draw-the-turn-arrow-not-a-black-square.patch \
    file://0020-Touchscreen-support-for-plugins-keyboard-dialog-fit-.patch \
    file://0021-Radio-AM-FM-switch-presets-settings-at-the-top-right.patch \
    file://0022-About-Ozark-branding-built-with-OpenDash.patch \
    file://0023-Bluetooth-and-Local-players-now-playing-view-library.patch \
    file://0024-Network-show-the-hotspot-s-bands.patch \
    file://0025-Settings-Lighting-WLED-controllers.patch \
    file://0026-Settings-Update-install-software-updates-online-or-f.patch \
    file://0027-Bluetooth-player-follow-the-phone-s-track-and-play-p.patch \
    file://0028-Settings-Lighting-GPIO-2-as-a-data-pin.patch \
    file://0029-Lighting-pages-fit-the-screen-width.patch \
    file://0030-Bluetooth-reconnect-the-last-phone-until-it-s-in-ran.patch \
    file://0031-Settings-Update-warn-not-to-cut-power-while-installi.patch \
    file://0032-Settings-Update-drop-the-note-on-how-updates-work.patch \
    file://0033-Versions-read-vX.Y.Z_mmddyy.patch \
    file://0034-Settings-Update-OTA-Update-section-plain-answers-for.patch \
    file://0035-Bluetooth-one-reconnect-at-start-and-say-why-each-at.patch \
    file://0036-Settings-Update-scan-usb-newest-file-selected.patch \
    file://0037-Vehicle-page-Material-3-gauges-trouble-codes-and-tir.patch \
    file://0038-Material-3-look-colour-scheme-from-the-theme-colour-.patch \
    file://0039-Stylesheet-scale-pixel-lengths-in-place-Vehicle-sett.patch \
    file://0040-Settings-swipe-the-tab-bar-instead-of-arrow-buttons.patch \
    file://0041-Android-Auto-page-whole-icon-Android-Auto-will-conne.patch \
    file://0042-Settings-Phone-tab-becomes-Bluetooth-with-add-device.patch \
    file://0043-Remote-control-org.ozark.Dash1-for-the-phone-app-pai.patch \
    file://0044-Settings-Update-USB-update-files-found-and-selected-.patch \
    file://0045-Settings-Date-Time-the-clock-and-time-zone-set-by-ha.patch \
    file://0046-The-Ozark-Remote-app-s-look-and-an-Overview-page.patch \
    file://0047-The-phone-s-calls-and-notifications-a-banner-over-an.patch \
    file://0048-Overview-direction-full-width-control-bar-floating-nav.patch \
    file://0049-Android-Auto-open-when-connected.patch \
    file://0050-Radio-the-Minimal-design.patch \
    file://0051-Media-Bluetooth-and-Local-players.patch \
    file://0052-Equalizer-curve-and-sliders.patch \
    file://0053-Sizes-for-180-DPI-text.patch \
    file://0054-Settings-Update-modules.patch \
    file://0055-Date-time-button-label.patch \
    file://0056-Accessories-page.patch \
    file://0057-Camera-page.patch \
    file://0058-Settings-tiles.patch \
    file://0059-Accessories-switcher.patch \
    file://0060-Vehicle-look.patch \
    file://0061-Overview-one-screen.patch \
    file://0062-Side-bar-page-names-at-the-side-bar-s-scale.patch \
    file://0063-Settings-Restart-on-the-home-s-last-tile-not-in-Gene.patch \
    file://0064-Settings-Network-Wi-Fi-joining-networks-with-a-secon.patch \
    file://0065-Text-fields-a-long-value-is-shortened-not-the-page-w.patch \
    file://0066-Accessories-the-Overview-s-margins.patch \
    file://0067-Dialogs-outlined-and-lifted-off-the-page.patch \
    file://0068-Sentence-case-throughout.patch \
    file://0069-Settings-Update-Stable-Beta-channel.patch \
    file://0070-Settings-Network-SSH-turned-on-through-a-wizard.patch \
    file://0071-SSH-one-Enable-Disable-button-the-password-typed-Nex.patch \
    file://0072-Settings-Network-cards-like-the-phone-app-and-pop-up.patch \
    file://0073-Settings-every-page-as-cards-like-the-Network-page-a.patch \
    file://0074-Android-Auto-fills-its-page-when-the-phone-connects-.patch \
    file://0075-Update-Modules-only-recognised-modules-each-with-its.patch \
    file://0076-Equalizer-set-the-bands-through-PipeWire-pw-cli-inst.patch \
    file://0077-Overview-the-truck-card-keeps-its-share-long-titles-.patch \
    file://0078-Settings-back-to-the-tiles-after-going-to-another-pa.patch \
    file://0079-Network-SSH-just-Enabled-or-Disabled-and-the-button-.patch \
    file://0080-Settings-a-bold-arrow-in-a-round-button-for-Back.patch \
    file://0081-Phone-banner-a-text-is-two-lines-not-half-the-screen.patch \
    file://0082-Overview-a-dash-at-each-tire-with-no-pressure-yet.patch \
    file://0083-Updates-asked-about-over-any-page-online-and-from-US.patch \
    file://0084-RTL-SDR-radio-stereo-FM-through-GStreamer-no-freeze-.patch \
    file://0085-Radio-the-RTL-SDR-is-the-Radio-tab-s-tuner-FM-only.patch \
    file://0086-RTL-SDR-radio-smooth-playback-no-late-chunks-dropped.patch \
    file://0087-Media-the-radio-and-the-other-players-take-turns-rad.patch \
    file://0088-Radio-seek-and-scan-10-presets-readable-selected-pre.patch \
    file://0089-Overview-now-playing-follows-what-is-playing.patch \
    file://0090-Updates-release-notes-popups-a-progress-banner-quiet.patch \
    file://0091-Media-one-source-at-a-time.patch \
    file://0092-Radio-seek-stations-by-power-above-the-empty-channel.patch \
    file://0093-Radio-HD-Radio-first-analog-when-there-s-none.patch \
    file://0094-Radio-RDS-on-analog-stations-quicker-back-to-analog-.patch \
    file://0095-Radio-RDS-diagnosis-in-the-log-braces-in-RadioText-d.patch \
    file://0096-Settings-Appearance-Background-off-road-pictures-beh.patch \
    file://0097-Radio-no-HD-Radio-RDS-stays.patch \
    file://0098-Background-the-cards-the-side-rail-and-the-bottom-ba.patch \
    file://0099-Overview-Now-playing-s-buttons-in-its-heading-the-so.patch \
    file://0100-Radio-a-bigger-labelled-Play-Stop-a-noise-filter-swi.patch \
    file://0101-Settings-Advanced-the-radio-tuner-s-noise-filter-and.patch \
    file://0102-Settings-Update-a-Testing-channel.patch \
    file://0103-Settings-Restart-at-the-top-the-tiles-back-to-three-.patch \
    file://0104-Android-Auto-s-navigation-turns-the-radio-down-not-o.patch \
    file://0105-Radio-turn-its-stream-down-with-wpctl-no-pactl-in-th.patch \
    file://0106-Settings-the-tiles-see-through-over-a-background.patch \
    file://0107-Radio-the-presets-across-the-whole-page.patch \
    file://trailcommand;subdir=git/plugins/launcher \
    file://lighting/common \
    file://lighting/interior_lighting \
    file://lighting/exterior_lighting \
    file://opendash.service \
    file://dash.conf \
    file://org.ozark.Dash1.conf \
    file://psplash-ozark-img.png \
    file://backgrounds/ \
"
SRCREV = "2d56f99cff5990e420297ca02e7cf45fe2aebb81"
PV = "0.0+git"

S = "${WORKDIR}/git"

# Unpack lighting/ fresh: files removed from it must not linger from an earlier build
do_unpack[cleandirs] += "${WORKDIR}/lighting"

DEPENDS = " \
    openauto aasdk boost libusb1 openssl protobuf protobuf-native \
    rtaudio taglib bluez-qt \
    qtbase qtmultimedia qtconnectivity qtdeclarative qtserialbus qtserialport \
    qtwebsockets qtsvg \
    qt-gstreamer gstreamer1.0 gstreamer1.0-plugins-base gstreamer1.0-plugins-bad \
"

inherit cmake_qt5 pkgconfig systemd

# No rpath: do_install copies the build tree's binary, which would otherwise
# keep an rpath into the build directory
EXTRA_OECMAKE = "-DGST_BUILD=TRUE -DCMAKE_SKIP_RPATH=ON"

# The app launcher plugin embeds other programs' X11 windows; Ozark OS has no X11
do_configure:prepend() {
    rm -rf ${S}/plugins/launcher/app

    # Interior and Exterior Lighting: two launcher plugins sharing lighting/common
    # (a D-Bus client of ozark-lightd). Dash builds each plugins/launcher/<name>/
    # from the .cpp files inside it, so each gets its own copy.
    for plugin in interior_lighting exterior_lighting; do
        rm -rf ${S}/plugins/launcher/$plugin
        cp -r ${WORKDIR}/lighting/$plugin ${S}/plugins/launcher/
        cp ${WORKDIR}/lighting/common/* ${S}/plugins/launcher/$plugin/
    done
}

# Dash writes its binary to bin/ and plugins to lib/plugins/<type>/ in the
# source tree, and finds plugins at <binary dir>/../lib/plugins. Keep that
# layout under /usr/lib/opendash. The command is "opendash", because /usr/bin/dash
# is the Debian Almquist shell.
do_install() {
    install -d ${D}${libdir}/opendash/bin ${D}${libdir}/opendash/lib ${D}${bindir}
    install -m 0755 ${S}/bin/dash ${D}${libdir}/opendash/bin/dash
    cp -R --no-dereference --preserve=mode,links ${S}/lib/plugins ${D}${libdir}/opendash/lib/

    # Ozark's own plugins must be there: a missing SRC_URI entry still builds, just without them
    for plugin in launcher/libtrailcommand.so launcher/libinterior_lighting.so launcher/libexterior_lighting.so; do
        [ -f ${D}${libdir}/opendash/lib/plugins/$plugin ] || bbfatal "Dash plugin missing from the build: $plugin"
    done
    ln -sf ../lib/opendash/bin/dash ${D}${bindir}/opendash

    install -d ${D}${systemd_system_unitdir}
    install -m 0644 ${WORKDIR}/opendash.service ${D}${systemd_system_unitdir}/

    install -d ${D}${datadir}/opendash
    install -m 0644 ${WORKDIR}/psplash-ozark-img.png ${D}${datadir}/opendash/splash.png

    # Settings > Appearance > Background: the off-road backgrounds, dark and
    # light (drawn by backgrounds/generate.py)
    install -d ${D}${datadir}/opendash/backgrounds
    install -m 0644 ${WORKDIR}/backgrounds/*.jpg ${D}${datadir}/opendash/backgrounds/

    # System-wide defaults (the Accessories plugins); user changes go to ~/.config
    install -d ${D}${sysconfdir}/xdg/openDsh
    install -m 0644 ${WORKDIR}/dash.conf ${D}${sysconfdir}/xdg/openDsh/dash.conf

    # org.ozark.Dash1: what ozark-remoted (the phone app) controls
    install -d ${D}${datadir}/dbus-1/system.d
    install -m 0644 ${WORKDIR}/org.ozark.Dash1.conf ${D}${datadir}/dbus-1/system.d/
}

SYSTEMD_SERVICE:${PN} = "opendash.service"
SYSTEMD_AUTO_ENABLE = "enable"

FILES:${PN} += "${libdir}/opendash ${datadir}/opendash ${datadir}/dbus-1/system.d"

# Media > Local plays files through QtMultimedia's GStreamer backend: playbin,
# decoders for MP3, FLAC, Ogg Vorbis/Opus and WAV (with their tags), and the
# PulseAudio output. (AAC/M4A would need gstreamer1.0-libav, i.e. FFmpeg.)
LOCAL_PLAYER_GST = " \
    gstreamer1.0-plugins-base-playback \
    gstreamer1.0-plugins-base-typefindfunctions \
    gstreamer1.0-plugins-base-audioconvert \
    gstreamer1.0-plugins-base-audioresample \
    gstreamer1.0-plugins-base-volume \
    gstreamer1.0-plugins-base-ogg \
    gstreamer1.0-plugins-base-vorbis \
    gstreamer1.0-plugins-base-opus \
    gstreamer1.0-plugins-good-pulseaudio \
    gstreamer1.0-plugins-good-autodetect \
    gstreamer1.0-plugins-good-mpg123 \
    gstreamer1.0-plugins-good-flac \
    gstreamer1.0-plugins-good-wavparse \
    gstreamer1.0-plugins-good-audioparsers \
    gstreamer1.0-plugins-good-id3demux \
"

# The Camera page: network cameras (RTSP), the mirror (videoflip), the guide
# lines (rsvgoverlay), and the test picture for a "test:<pattern>" address
CAMERA_GST = " \
    gstreamer1.0-plugins-good-rtsp \
    gstreamer1.0-plugins-good-rtp \
    gstreamer1.0-plugins-good-rtpmanager \
    gstreamer1.0-plugins-good-udp \
    gstreamer1.0-plugins-good-videofilter \
    gstreamer1.0-plugins-bad-rsvg \
    gstreamer1.0-plugins-base-videotestsrc \
"

RDEPENDS:${PN} += " \
    pipewire-tools \
    ozark-display \
    qtbase-plugins \
    qtdeclarative-qmlplugins \
    qtmultimedia-plugins \
    qtmultimedia-qmlplugins \
    qtsvg-plugins \
    ttf-barlow-condensed \
    ttf-roboto \
    ${LOCAL_PLAYER_GST} \
    qtserialbus-plugins \
    qt-gstreamer \
    gstreamer1.0-plugins-base-app \
    gstreamer1.0-plugins-base-videoconvertscale \
    gstreamer1.0-plugins-good-videocrop \
    gstreamer1.0-plugins-good-debug \
    gstreamer1.0-plugins-good-video4linux2 \
    gstreamer1.0-plugins-bad-videoparsersbad \
    ${CAMERA_GST} \
    bluez5 \
    ozark-lightd \
    ${RADIO_RTLSDR} \
"
# The RTL-SDR radio plugin (Media > Radio, 'Rtl Sdr'): rtl_fm_streamer
# demodulates, gst-launch-1.0 plays its WAV stream over HTTP into the sound
# server (with RDS)
RADIO_RTLSDR = " \
    rtl-fm-streamer \
    gstreamer1.0 \
    gstreamer1.0-plugins-good-soup \
    gstreamer1.0-plugins-good-wavparse \
    gstreamer1.0-plugins-good-pulseaudio \
    gstreamer1.0-plugins-base-audioconvert \
    gstreamer1.0-plugins-base-audioresample \
"
# ozark-lightd: the lighting tabs' controller service
