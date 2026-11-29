#!/usr/bin/env bash
# Captures deterministic screenshots from the iOS Simulator (macOS + Xcode required).
#
#   scripts/capture_screenshots.sh [output_dir]
#
# Writes:
#   $OUT/en and $OUT/ko  — App Store set (en-US + ko)
#   $OUT/full/en         — every main screen, English demo only
#
# Uses Debug-only `-screenshotScene <scene>` (Sources/App/ScreenshotMode.swift).
# Picks a 6.9" "Pro Max" simulator (1320x2868).
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="${1:-screenshots-out}"
DERIVED="DerivedData/screens"
BUNDLE_ID="com.jaekwang.tradeinvoice"

APPSTORE_SCENES=(
  "documents:01-documents"
  "estimate:02-estimate"
  "voice:03-voice-review"
  "markup:04-markup"
  "payments:05-payments"
  "signature:06-signature"
  "pdf:07-pdf"
  "backup:08-backup"
  "paywall:09-paywall"
)
FULL_SCENES=(
  "documents:01-documents"
  "estimate:02-estimate-draft"
  "itemEditor:03-item-editor"
  "presets:04-presets"
  "voice:05-voice-review"
  "markup:06-markup"
  "invoiceDraft:07-invoice-draft"
  "invoiceSigned:08-invoice-signed-partial"
  "invoicePaid:09-invoice-paid"
  "invoiceOverdue:10-invoice-overdue"
  "estimateSigned:11-estimate-signed"
  "recordPayment:12-record-payment"
  "signature:13-signature"
  "pdf:14-pdf-page1"
  "pdfPage2:15-pdf-page2"
  "share:16-share-sheet"
  "clients:17-clients"
  "clientDetail:18-client-detail"
  "settings:19-settings"
  "profile:20-business-profile"
  "paymentMethods:21-payment-methods"
  "backup:22-backup"
  "paywall:23-paywall"
  "quota:24-quota-reached"
)
LANGS=("en:en_US" "ko:ko_KR")

sleep_for() {
  case "$1" in
    pdf|pdfPage2|share|signature|markup|voice|presets|quota|itemEditor|recordPayment|clientDetail|profile|paywall) echo 10 ;;
    *) echo 8 ;;
  esac
}

command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate >/dev/null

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

if ! xcodebuild build -project TradeInvoice.xcodeproj -scheme TradeInvoice -configuration Debug \
  -destination "id=$UDID" -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO > xcodebuild.log 2>&1; then
  echo "xcodebuild failed; last diagnostics:"
  grep -E "error:|warning:.*error|BUILD FAILED" xcodebuild.log | head -n 80 || true
  tail -n 40 xcodebuild.log
  exit 1
fi
tail -n 5 xcodebuild.log
APP=$(find "$DERIVED/Build/Products" -maxdepth 2 -name 'TradeInvoice.app' -print -quit)
[ -n "$APP" ] || { echo "TradeInvoice.app not found"; exit 1; }
xcrun simctl install "$UDID" "$APP"

capture_list() {
  local dest="$1" lang="$2" locale="$3"; shift 3
  mkdir -p "$dest"
  local scene name file
  for scene in "$@"; do
    name="${scene%%:*}"; file="${scene##*:}"
    xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
    xcrun simctl launch "$UDID" "$BUNDLE_ID" -screenshotScene "$name" \
      -AppleLanguages "($lang)" -AppleLocale "$locale" >/dev/null
    sleep "$(sleep_for "$name")"
    xcrun simctl io "$UDID" screenshot --type=png "$dest/$file.png" >/dev/null
    echo "captured $dest/$file.png"
  done
}

rm -rf "$OUT"
for lang in "${LANGS[@]}"; do
  code="${lang%%:*}"; locale="${lang##*:}"
  capture_list "$OUT/$code" "$code" "$locale" "${APPSTORE_SCENES[@]}"
done
capture_list "$OUT/full/en" "en" "en_US" "${FULL_SCENES[@]}"

xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl status_bar "$UDID" clear || true

python3 - "$OUT" <<'PY'
import struct, sys, pathlib
for p in sorted(pathlib.Path(sys.argv[1]).rglob("*.png")):
    w, h = struct.unpack(">II", p.read_bytes()[16:24])
    print(f"{p}: {w}x{h}")
PY
