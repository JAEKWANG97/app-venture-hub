#!/usr/bin/env bash
# Captures deterministic App Store screenshots from the iOS Simulator (macOS + Xcode required).
#
#   scripts/capture_screenshots.sh [output_dir]        # default: screenshots-out
#
# Uses the Debug-only launch argument `-screenshotScene <scene>` (see Sources/App/ScreenshotMode.swift):
# the built-in sample photo and fixed tilt values replace the live camera / CoreMotion.
# Picks a 6.9" "Pro Max" simulator (1320x2868) and captures English + Korean sets.
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="${1:-screenshots-out}"
DERIVED="DerivedData/screens"
BUNDLE_ID="com.jaekwang.anglefinder"
SCENES=("onboarding:01-onboarding" "camera:02-camera-level" "photo:03-photo-measure" "level:04-level-tilt" "bubble:05-level-bubble" "paywall:06-paywall")
LANGS=("en:en_US" "ko:ko_KR")

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate >/dev/null

# Prefer iPhone 16 Pro Max, otherwise any available iOS "Pro Max" simulator (all 6.9" = 1320x2868).
read -r UDID NAME < <(xcrun simctl list devices available -j | python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
cands = [(rt, d) for rt, ds in devices.items() if "iOS" in rt for d in ds if "Pro Max" in d["name"]]
if not cands:
    sys.exit("no Pro Max simulator available")
preferred = [c for c in cands if c[1]["name"] == "iPhone 16 Pro Max"]
rt, d = (preferred or sorted(cands, key=lambda c: c[0]))[-1]
print(d["udid"], d["name"].replace(" ", "_"))
')
NAME="${NAME//_/ }"
echo "Using simulator: $NAME ($UDID)"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b >/dev/null
xcrun simctl ui "$UDID" appearance light
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularMode active --cellularBars 4 --wifiBars 3 || true

if ! xcodebuild build -project TrueAngle.xcodeproj -scheme TrueAngle -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO > xcodebuild.log 2>&1; then
  echo "xcodebuild failed; last diagnostics:"
  grep -E "error:|warning:.*error|BUILD FAILED" xcodebuild.log | head -n 80 || true
  tail -n 40 xcodebuild.log
  exit 1
fi
tail -n 5 xcodebuild.log
APP=$(find "$DERIVED/Build/Products" -maxdepth 2 -name 'TrueAngle.app' -print -quit)
[ -n "$APP" ] || { echo "TrueAngle.app not found"; exit 1; }
xcrun simctl install "$UDID" "$APP"

rm -rf "$OUT"
for lang in "${LANGS[@]}"; do
  code="${lang%%:*}"; locale="${lang##*:}"
  mkdir -p "$OUT/$code"
  for scene in "${SCENES[@]}"; do
    name="${scene%%:*}"; file="${scene##*:}"
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE_ID" -screenshotScene "$name" \
      -AppleLanguages "($code)" -AppleLocale "$locale" >/dev/null
    sleep 7
    xcrun simctl io "$UDID" screenshot --type=png "$OUT/$code/$file.png" >/dev/null
    echo "captured $OUT/$code/$file.png"
  done
done
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear || true

# Report pixel sizes.
python3 - "$OUT" <<'PY'
import struct, sys, pathlib
for p in sorted(pathlib.Path(sys.argv[1]).rglob("*.png")):
    w, h = struct.unpack(">II", p.read_bytes()[16:24])
    print(f"{p}: {w}x{h}")
PY
