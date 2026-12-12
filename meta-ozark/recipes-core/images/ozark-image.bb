require ozark-image-base.bb

SUMMARY = "Ozark OS image"
DESCRIPTION = "Splash, then OpenDash (Android Auto head unit, with the TrailCommand \
plugin) fullscreen on EGLFS. The hello-ozark recipe is still there for display \
bring-up: add it to IMAGE_INSTALL and stop opendash.service."

IMAGE_INSTALL:append = " \
    opendash \
    ozark-audio \
    ozark-lightd \
    ozark-vehicled \
    ozark-remoted \
    ozark-modulesd \
"

# Wi-Fi hotspot for wireless Android Auto (the board's Wi-Fi; QEMU has none),
# and Settings > Network: Ethernet, LTE, sharing the internet over the hotspot
IMAGE_INSTALL:append:ozarkab = " ozark-hotspot ozark-network"

# Software updates (Settings > Update) into the other system slot, and the
# data partition that keeps settings across them. The update (ozark-swu)
# carries this image's root filesystem as ext4.
IMAGE_INSTALL:append:ozarkab = " ozark-update ozark-data"
IMAGE_FSTYPES:append:ozarkab = " ext4.zst"

# Rockchip: Android Auto's video through the Hantro VPU (v4l2slh264dec,
# openauto 0008); meta-rockchip turns on v4l2codecs in gst-plugins-bad
IMAGE_INSTALL:append:rockchip = " gstreamer1.0-plugins-bad-v4l2codecs"

# The UI owns the display; no login prompt on the screen.
# (Serial console and SSH still work on dev images.)
ROOTFS_POSTPROCESS_COMMAND += "ozark_mask_tty1_getty; ozark_mask_psplash_systemd; "

ozark_mask_tty1_getty() {
    install -d ${IMAGE_ROOTFS}${sysconfdir}/systemd/system
    ln -sf /dev/null ${IMAGE_ROOTFS}${sysconfdir}/systemd/system/getty@tty1.service
}

# psplash-systemd quits the splash as soon as boot finishes, which is before
# Dash can draw: the screen would go black in between. The UI service stops
# psplash itself once it is on screen (see opendash.service).
ozark_mask_psplash_systemd() {
    ln -sf /dev/null ${IMAGE_ROOTFS}${sysconfdir}/systemd/system/psplash-systemd.service
}

# Time zone: the phone app sets it (system.time.set in ozark-remoted) by
# pointing /etc/ozark/localtime at a zone file. /etc/ozark is kept on the
# data partition (ozark-data), so the zone survives restarts and updates;
# until the app has set one, the link is missing and the time shows as UTC.
IMAGE_INSTALL:append = " tzdata"
ROOTFS_POSTPROCESS_COMMAND += "ozark_localtime_link; "

# SSH's host keys on the data partition, so an update doesn't change them
# (ozark-net ssh makes /etc/ozark/dropbear)
ROOTFS_POSTPROCESS_COMMAND += "ozark_dropbear_keys_link; "

ozark_dropbear_keys_link() {
    if [ -d ${IMAGE_ROOTFS}${sysconfdir}/dropbear ]; then
        rm -rf ${IMAGE_ROOTFS}${sysconfdir}/dropbear
        ln -s ozark/dropbear ${IMAGE_ROOTFS}${sysconfdir}/dropbear
    fi
}

ozark_localtime_link() {
    install -d ${IMAGE_ROOTFS}${sysconfdir}/ozark
    rm -f ${IMAGE_ROOTFS}${sysconfdir}/localtime ${IMAGE_ROOTFS}${sysconfdir}/timezone
    ln -s ozark/localtime ${IMAGE_ROOTFS}${sysconfdir}/localtime
}
