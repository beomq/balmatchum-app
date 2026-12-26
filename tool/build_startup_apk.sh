#!/usr/bin/env bash
# This APK is only for a fresh emulator. Never build an upload bundle here.
set -euo pipefail
umask 077
platform=${1:-android-x64}
case "$platform" in android-x64|android-arm64) ;; *) exit 2 ;; esac
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export BALMATCHUM_DEV_STORE_FILE="$work/startup.p12"
BALMATCHUM_DEV_STORE_PASSWORD=$(openssl rand -hex 20)
export BALMATCHUM_DEV_STORE_PASSWORD
export BALMATCHUM_DEV_KEY_PASSWORD="$BALMATCHUM_DEV_STORE_PASSWORD"
keytool -genkeypair -storetype PKCS12 -keyalg RSA -keysize 2048 -validity 1 \
  -keystore "$BALMATCHUM_DEV_STORE_FILE" -storepass:env BALMATCHUM_DEV_STORE_PASSWORD \
  -alias balmatchum-dev-upload -dname 'CN=Disposable Startup Test'

# Shared CMake tasks can otherwise pull prod signing into a dev-only APK.
init_script=$(cd "$(dirname "$0")" && pwd)/startup.gradle

# Only this test APK uses Google's sample ID instead of an upload ID.
export ADMOB_TEST_ADS=true
fvm flutter pub get --enforce-lockfile
# Let Flutter regenerate the release-only plugin list after pub get.
fvm flutter build apk --config-only --release --flavor dev --target-platform "$platform"
android/gradlew -p android --no-daemon --init-script "$init_script" \
  :app:assembleDevRelease -Ptarget-platform="$platform" -x :app:validateDevReleaseAdmobAppId
