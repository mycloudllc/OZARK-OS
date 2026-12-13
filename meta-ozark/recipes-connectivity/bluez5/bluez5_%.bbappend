FILESEXTRAPATHS:prepend := "${THISDIR}/files:"

SRC_URI += " \
    file://ozark.conf \
    file://main.conf \
    file://0001-device-connect-phones-over-BR-EDR.patch \
    file://ozark-bt-sco \
    file://ozark-bt-sco.service \
    file://99-ozark-bt-sco.rules \
"

do_install:append() {
    install -d ${D}${systemd_system_unitdir}/bluetooth.service.d
    install -m 0644 ${WORKDIR}/ozark.conf ${D}${systemd_system_unitdir}/bluetooth.service.d/
    install -d ${D}${sysconfdir}/bluetooth
    install -m 0644 ${WORKDIR}/main.conf ${D}${sysconfdir}/bluetooth/main.conf
    # Call audio (SCO) over HCI on Broadcom adapters, at boot and on re-adding
    install -d ${D}${libexecdir} ${D}${nonarch_base_libdir}/udev/rules.d
    install -m 0755 ${WORKDIR}/ozark-bt-sco ${D}${libexecdir}/
    install -m 0644 ${WORKDIR}/ozark-bt-sco.service ${D}${systemd_system_unitdir}/
    install -m 0644 ${WORKDIR}/99-ozark-bt-sco.rules ${D}${nonarch_base_libdir}/udev/rules.d/
}

SYSTEMD_SERVICE:${PN} += "ozark-bt-sco.service"

FILES:${PN} += "${systemd_system_unitdir}/bluetooth.service.d ${libexecdir}/ozark-bt-sco ${nonarch_base_libdir}/udev/rules.d/99-ozark-bt-sco.rules"
