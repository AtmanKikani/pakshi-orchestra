#!/usr/bin/env bash
# Builds a release APK with only the Xeno-canto key passed in (from the git-ignored .env).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
# the AI model is bundled (int8, 237 MB); kept out of git, copied in for the build
# LITE=1 leaves it out (about 140 MB smaller; the AI composer then shows as not installed)
rm -rf "$ROOT/app/assets/model"
if [ "${LITE:-0}" != 1 ]; then
  mkdir -p "$ROOT/app/assets/model"
  cp "$ROOT/tools/model/weights/"model_{base,token}.int8.onnx "$ROOT/app/assets/model/"
fi
python3 "$ROOT/tools/sync_assets.py"
if [ "${PUBLIC:-0}" = 1 ]; then
  # public builds carry no API keys (live Xeno-canto search is off); everything else works offline
  : > "$ROOT/app/.dart_defines.env"
else
  grep -E '^(XC_API_KEY|MODEL_URL)=' "$ROOT/.env" > "$ROOT/app/.dart_defines.env"
fi
cd "$ROOT/app"
flutter build apk --release --dart-define-from-file=.dart_defines.env "$@"
mkdir -p "$ROOT/dist"
cp build/app/outputs/flutter-apk/app-release.apk "$ROOT/dist/pakshi-orchestra.apk"
echo "APK: $ROOT/dist/pakshi-orchestra.apk"
