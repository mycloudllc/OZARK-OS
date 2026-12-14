SUMMARY = "Ozark OS sound system"
DESCRIPTION = "System-wide PipeWire with WirePlumber: the equalizer (ozark-eq10) in \
front of the sound card as the default output, the Orange Pi 3B's onboard mic as \
the default input, Bluetooth music (A2DP sink) and hands-free calls (HFP, \
PipeWire's native backend) that play to and record from those, and PipeWire's \
PulseAudio server for Dash, OpenAuto and RtAudio. ALSA's default device goes \
through it, so Dash's volume control (amixer Master) sets the real output volume."
LICENSE = "MIT"
LIC_FILES_CHKSUM = "file://${COMMON_LICENSE_DIR}/MIT;md5=0835ade698e0bcf8506ecda2f7b4f302"

SRC_URI = " \
    file://pipewire-ozark.conf \
    file://pipewire-pulse-ozark.conf \
    file://wireplumber-ozark.conf \
    file://ozark-pipewire-pulse.service \
    file://client.conf \
    file://ozark-audio.conf \
    file://ozark-audio-paths \
    file://99-ozark-audio-paths.rules \
"

S = "${WORKDIR}"

inherit systemd allarch

do_install() {
    install -d ${D}${sysconfdir}/pipewire/pipewire.conf.d \
               ${D}${sysconfdir}/pipewire/pipewire-pulse.conf.d \
               ${D}${sysconfdir}/wireplumber/wireplumber.conf.d \
               ${D}${sysconfdir}/pulse/client.conf.d \
               ${D}${datadir}/dbus-1/system.d \
               ${D}${systemd_system_unitdir}
    install -m 0644 ${S}/pipewire-ozark.conf ${D}${sysconfdir}/pipewire/pipewire.conf.d/10-ozark.conf
    install -m 0644 ${S}/pipewire-pulse-ozark.conf ${D}${sysconfdir}/pipewire/pipewire-pulse.conf.d/10-ozark.conf
    install -m 0644 ${S}/wireplumber-ozark.conf ${D}${sysconfdir}/wireplumber/wireplumber.conf.d/10-ozark.conf
    install -m 0644 ${S}/client.conf ${D}${sysconfdir}/pulse/client.conf.d/ozark.conf
    install -m 0644 ${S}/ozark-audio.conf ${D}${datadir}/dbus-1/system.d/
    install -m 0644 ${S}/ozark-pipewire-pulse.service ${D}${systemd_system_unitdir}/

    # WirePlumber's system unit isn't enabled by its recipe: start it with
    # PipeWire, as its [Install] section asks (WantedBy=pipewire.service)
    install -d ${D}${sysconfdir}/systemd/system/pipewire.service.wants
    ln -sf ${systemd_system_unitdir}/wireplumber.service \
        ${D}${sysconfdir}/systemd/system/pipewire.service.wants/wireplumber.service

    # Orange Pi 3B: switch on the RK809's jack and mic (a no-op on other cards)
    install -d ${D}${libexecdir} ${D}${nonarch_base_libdir}/udev/rules.d
    install -m 0755 ${S}/ozark-audio-paths ${D}${libexecdir}/
    install -m 0644 ${S}/99-ozark-audio-paths.rules ${D}${nonarch_base_libdir}/udev/rules.d/
}

SYSTEMD_SERVICE:${PN} = "ozark-pipewire-pulse.service"
SYSTEMD_AUTO_ENABLE = "enable"

FILES:${PN} += " \
    ${datadir}/dbus-1/system.d \
    ${sysconfdir}/systemd/system/pipewire.service.wants \
    ${libexecdir} \
    ${nonarch_base_libdir}/udev/rules.d \
"
CONFFILES:${PN} = " \
    ${sysconfdir}/pipewire/pipewire.conf.d/10-ozark.conf \
    ${sysconfdir}/pipewire/pipewire-pulse.conf.d/10-ozark.conf \
    ${sysconfdir}/wireplumber/wireplumber.conf.d/10-ozark.conf \
    ${sysconfdir}/pulse/client.conf.d/ozark.conf \
"

RDEPENDS:${PN} = " \
    pipewire \
    pipewire-pulse \
    pipewire-tools \
    pipewire-spa-plugins-meta \
    pipewire-modules-meta \
    wireplumber \
    wireplumber-scripts \
    wireplumber-modules-meta \
    pulseaudio-misc \
    ozark-eq10 \
    rnnoise-ladspa \
    alsa-plugins-pulseaudio-conf \
    alsa-utils-amixer \
    bluez5 \
"
