# Ozark OS: only what the head unit uses, instead of meta-multimedia's desktop
# default (libcamera, flatpak, JACK, AirPlay, avahi, GStreamer, V4L2, ...):
# ALSA, Bluetooth (A2DP music and hands-free calls with the native backend, no
# oFono), the system service, the PulseAudio server for Dash/OpenAuto/RtAudio
# (pipewire-pulse), WirePlumber, the tools (pw-cli for Dash's equalizer), and
# WebRTC echo cancelling for calls (module-echo-cancel, ozark-audio).
PACKAGECONFIG:class-target = " \
    alsa bluez systemd systemd-system-service pulseaudio wireplumber \
    pw-cat sndfile udev volume readline webrtc-echo-cancelling \
"
