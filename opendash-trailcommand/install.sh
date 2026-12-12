#!/bin/sh
# Copies the TrailCommand plugin into a checkout of OpenDash. Then rebuild Dash as usual.
#   ./install.sh /path/to/dash
set -e
DASH=${1:?usage: ./install.sh /path/to/dash}
[ -d "$DASH/plugins/launcher" ] || { echo "$DASH does not look like an OpenDash checkout (no plugins/launcher)"; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"
rm -rf "$DASH/plugins/launcher/trailcommand"
cp -r "$HERE/plugins/launcher/trailcommand" "$DASH/plugins/launcher/"
echo "Installed to $DASH/plugins/launcher/trailcommand"
echo "Next: rebuild Dash (see its README). Then, in Dash, open the Accessories page (the launcher), tap its"
echo "settings button, choose the plugin 'trailcommand' and press load."
