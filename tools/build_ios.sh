#!/bin/bash
# Compile locally on a Mac; never signs, uploads, or publishes an app.
set -euo pipefail

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo 'Compilarea iOS necesită un Mac cu Xcode și CocoaPods.' >&2
  exit 1
fi

case "${1:---simulator}" in
  --simulator|--device) build_target="${1:---simulator}" ;;
  *) echo 'Utilizare: bash tools/build_ios.sh [--simulator|--device]' >&2; exit 2 ;;
esac

project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
command -v flutter >/dev/null
command -v pod >/dev/null
xcodebuild -version
flutter --version
pod --version
python3 "$project_root/tools/check_ios_project.py"
cd "$project_root/app"
flutter pub get --enforce-lockfile
flutter analyze
flutter test test/platform_support_test.dart
if [[ "$build_target" == '--simulator' ]]; then
  flutter build ios --simulator --debug --no-pub --verbose
else
  flutter build ios --release --no-codesign --no-pub
  echo 'Build-ul este nesemnat. Pentru instalarea pe iPhone trebuie configurată semnarea în Xcode.'
fi
