#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
# A portable toolchain in ../.tools is used when present, otherwise the system one.
if [ -d ../.tools ]; then
  TOOLS="$(cd ../.tools && pwd)"
  export JAVA_HOME="$TOOLS/java/Contents/Home" ANDROID_HOME="$TOOLS/android-sdk" GRADLE_USER_HOME="$TOOLS/gradle"
  export PATH="$JAVA_HOME/bin:$TOOLS/flutter/bin:$PATH"
fi
export FLUTTER_SUPPRESS_ANALYTICS=true CI=true
flutter pub get
dart run build_runner build --delete-conflicting-outputs
dart analyze lib/main.dart lib/panorama*.dart test/panorama_test.dart
flutter test --no-pub -r expanded test/panorama_test.dart
flutter build apk --no-pub --release --target-platform=android-arm --build-name=0.13.0 --build-number=14
apk=build/app/outputs/apk/release/PanoramaTV-armeabi-v7a-release.apk
"${ANDROID_HOME:?set ANDROID_HOME}/build-tools/35.0.0/apksigner" verify --verbose "$apk"
[ ! -d ../.tools ] || cp "$apk" ../PanoramaTV-0.13.0-armeabi-v7a.apk
