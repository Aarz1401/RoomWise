#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
export JAVA_HOME="${JAVA_HOME:-/Applications/IntelliJ IDEA.app/Contents/jbr/Contents/Home}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
case "${SDK_NAME:-iphoneos}" in
  iphonesimulator*) target=IosSimulatorArm64 ;;
  *) target=IosArm64 ;;
esac
case "${CONFIGURATION:-Debug}" in
  Release) config=Release ;;
  *) config=Debug ;;
esac
./gradlew ":shared:link${config}Framework${target}" --console=plain
