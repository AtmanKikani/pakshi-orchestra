#!/usr/bin/env bash
# Builds a release APK with only the Xeno-canto key passed in (from the git-ignored .env).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
python3 "$ROOT/tools/sync_assets.py"
grep -E '^(XC_API_KEY|MODEL_URL)=' "$ROOT/.env" > "$ROOT/app/.dart_defines.env"
cd "$ROOT/app"
flutter build apk --release --dart-define-from-file=.dart_defines.env "$@"
mkdir -p "$ROOT/dist"
cp build/app/outputs/flutter-apk/app-release.apk "$ROOT/dist/pakshi-orchestra.apk"
echo "APK: $ROOT/dist/pakshi-orchestra.apk"
