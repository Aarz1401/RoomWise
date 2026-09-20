#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
python3 scripts/generate-xcode.py
xcodebuild -quiet -project iosApp/FitCheck.xcodeproj -target FitCheck -sdk iphoneos -configuration Debug CONFIGURATION_BUILD_DIR="$PWD/iosApp/build/device" CODE_SIGNING_ALLOWED=NO build
