#!/bin/bash
# Builds the Ozark Remote phone app (remote/app) as a release APK, in
# Flutter's Docker image, so the machine needs only Docker.
#
#   ./scripts/build-app.sh [OUTDIR]
#
# Writes OUTDIR/ozark-remote-<version>.apk (default OUTDIR: remote/app/build/out),
# <version> from pubspec.yaml. Its versionCode is the minutes since 1970, so
# each build is an update over the last, wherever it was built.
#
# Signing: with ANDROID_KEYSTORE (the keystore, base64), ANDROID_KEYSTORE_PASSWORD,
# ANDROID_KEY_ALIAS and ANDROID_KEY_PASSWORD set, the release key (the build
# machine passes the repository's secrets: docs/RELEASING.md). Without them it
# stops, unless OZARK_APP_DEBUG_KEY=1: then this machine's debug key, for an
# APK that installs fresh but can't update one signed with another key.
#
# OZARK_FLUTTER_CACHE: where pub and Gradle keep their downloads between
# builds (default: ~/.cache/ozark-flutter).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
APP="$ROOT/remote/app"
OUT=${1:-$APP/build/out}
IMAGE=ghcr.io/cirruslabs/flutter:3.27.1
CACHE=${OZARK_FLUTTER_CACHE:-$HOME/.cache/ozark-flutter}

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' "$APP/pubspec.yaml")
[ -n "$version" ] || { echo "No version in remote/app/pubspec.yaml" >&2; exit 1; }
code=$(( $(date +%s) / 60 ))

keydir="$APP/android"
cleanup() { rm -f "$keydir/key.properties" "$keydir/release.jks"; }
trap cleanup EXIT
if [ -n "${ANDROID_KEYSTORE:-}" ]; then
    for v in ANDROID_KEYSTORE_PASSWORD ANDROID_KEY_ALIAS ANDROID_KEY_PASSWORD; do
        [ -n "${!v:-}" ] || { echo "$v isn't set (docs/RELEASING.md)" >&2; exit 1; }
    done
    (umask 077
     printf '%s' "$ANDROID_KEYSTORE" | base64 -d > "$keydir/release.jks"
     printf 'storeFile=release.jks\nstorePassword=%s\nkeyAlias=%s\nkeyPassword=%s\n' \
         "$ANDROID_KEYSTORE_PASSWORD" "$ANDROID_KEY_ALIAS" "$ANDROID_KEY_PASSWORD" > "$keydir/key.properties")
    echo "Signing with the release key ($ANDROID_KEY_ALIAS)"
elif [ "${OZARK_APP_DEBUG_KEY:-}" = 1 ]; then
    echo "Signing with this machine's debug key: it won't update an app signed with another key"
else
    echo "No release key (ANDROID_KEYSTORE): see docs/RELEASING.md, or OZARK_APP_DEBUG_KEY=1" >&2
    exit 1
fi

mkdir -p "$CACHE/pub" "$CACHE/gradle" "$OUT"
# As root in the container (its Flutter SDK is root's); what it leaves in the
# checkout is handed back after, so the next checkout can clean it
docker run --rm \
    -v "$APP:/app" -w /app \
    -v "$CACHE/pub:/root/.pub-cache" \
    -v "$CACHE/gradle:/root/.gradle" \
    -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
    "$IMAGE" sh -c "
        flutter pub get &&
        flutter build apk --release --build-name '$version' --build-number '$code'
        rc=\$?
        chown -R \"\$HOST_UID:\$HOST_GID\" /app
        exit \$rc"

cp "$APP/build/app/outputs/flutter-apk/app-release.apk" "$OUT/ozark-remote-$version.apk"
echo "Built $OUT/ozark-remote-$version.apk (version $version, code $code)"
