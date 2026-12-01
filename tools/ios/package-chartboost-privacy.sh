#!/bin/sh
set -eu

# The static Chartboost framework does not copy its manifest into the app.
manifest=${SCRIPT_INPUT_FILE_1:?Missing Chartboost privacy manifest input path}
output_manifest=${SCRIPT_OUTPUT_FILE_0:?Missing Chartboost privacy manifest output path}
output_info=${SCRIPT_OUTPUT_FILE_1:?Missing Chartboost privacy bundle Info.plist output path}

if [ ! -f "$manifest" ]; then
    printf 'error: Chartboost privacy manifest is missing. Run pod install and verify the installed Chartboost SDK.\n' >&2
    exit 1
fi

digest=$(/usr/bin/openssl dgst -sha256 < "$manifest")
# SHA-256 of the iOS device manifest in the official Chartboost SDK 9.14.2 distribution.
if [ "${digest##* }" != 'db87687fdcbd1436c23043f40254a0830207fd52e57553d8fef07d34d37e6b56' ]; then
    printf 'error: Chartboost privacy manifest differs from the reviewed SDK 9.14.2 manifest. Verify the SDK and its App Privacy declarations.\n' >&2
    exit 1
fi

/bin/mkdir -p "${output_manifest%/*}"
/bin/cp "$manifest" "$output_manifest"
/bin/cat > "$output_info" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>com.corsairlabs.ludocheer.chartboost-privacy</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>ChartboostPrivacyInfo</string>
    <key>CFBundlePackageType</key><string>BNDL</string>
    <key>CFBundleShortVersionString</key><string>9.14.2</string>
    <key>CFBundleVersion</key><string>9.14.2</string>
</dict>
</plist>
PLIST
