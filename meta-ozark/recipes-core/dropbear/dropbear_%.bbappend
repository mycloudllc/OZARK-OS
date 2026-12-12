# Every image has the SSH server; release images leave it off until
# Settings > Network > SSH turns it on (ozark-net ssh, ozark-ssh.service), and
# only with a root password set. Development images (kas/dev.yml) start it
# at boot, as before.
OZARK_SSH_AT_BOOT ?= "disable"
SYSTEMD_AUTO_ENABLE:${PN} = "${OZARK_SSH_AT_BOOT}"

# Root may log in (with its password; an empty one only where dev's
# allow-empty-password adds -B): Poky's default has -w, no root logins
FILESEXTRAPATHS:prepend := "${THISDIR}/files:"
