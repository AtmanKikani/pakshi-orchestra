#!/usr/bin/env bash
# Builds a release APK with only the Xeno-canto key passed in (from the git-ignored .env).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT/tools/env.sh"
# the AI model is bundled (int8, 237 MB); kept out of git, copied in for the build
mkdir -p "$ROOT/app/assets/model"
for f in model_base.int8.onnx model_token.int8.onnx; do
  [ -f "$ROOT/app/assets/model/$f" ] || cp "$ROOT/tools/model/weights/$f" "$ROOT/app/assets/model/$f"
done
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
