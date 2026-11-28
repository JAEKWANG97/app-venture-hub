#!/usr/bin/env bash
# Captures actual Debug simulator frames. Usage: scripts/capture_screenshots.sh [output-dir]
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
out=$(python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).resolve())' "${1:-$root/appstore/screenshots}")
work=$(mktemp -d "${TMPDIR:-/tmp}/sproutgauge.XXXXXX")
udid=''
owned=false
cleanup() {
  if [[ -n "$udid" ]]; then
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    if $owned; then xcrun simctl delete "$udid" >/dev/null 2>&1 || true; fi
  fi
  rm -rf "$work"
}
trap cleanup EXIT
xcrun simctl list -j > "$work/simulators.json"
read -r model runtime < <(python3 - "$work/simulators.json" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
models = {m["name"]: m for m in d["devicetypes"]}
for name in ("iPhone 17 Pro Max", "iPhone 16 Pro Max"):
    m = models.get(name)
    if m:
        supported = m.get("minRuntimeVersion", 0)
        if isinstance(supported, int):
            supported = (supported >> 16, supported >> 8 & 255, supported & 255)
        else:
            supported = tuple(map(int, re.findall(r"\d+", supported)))
        runtimes = [(tuple(map(int, r["version"].split("."))), r["identifier"])
                    for r in d["runtimes"] if r.get("isAvailable") and r["name"].startswith("iOS")
                    and tuple(map(int, r["version"].split("."))) >= supported[:len(r["version"].split("."))]]
        if runtimes:
            print(m["identifier"], max(runtimes)[1])
            break
else:
    sys.exit("No supported 6.9-inch iPhone simulator runtime")
PY
)
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  read -r ready_udid ready_runtime < <(python3 - "$work/simulators.json" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))["devices"]
for runtime, entries in devices.items():
    for d in entries:
        if "iOS-18" in runtime and d.get("isAvailable") and d["name"] == "iPhone 16 Pro Max":
            print(d["udid"], runtime)
            sys.exit(0)
print("none none")
PY
  )
  if [[ "$ready_udid" != none ]]; then
    udid="$ready_udid"
    model="iPhone 16 Pro Max"
    runtime="$ready_runtime"
  fi
fi
if [[ -z "$udid" ]]; then
  udid=$(xcrun simctl create "SproutGauge Screenshots $" "$model" "$runtime")
  owned=true
fi
echo "Capturing 1320x2868 on $model / $runtime"
xcrun simctl boot "$udid" 2>/dev/null || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl ui "$udid" appearance light
xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active \
  --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
cd "$root"
xcodebuild build -project PlantLightMeter.xcodeproj -scheme PlantLightMeter -configuration Debug \
  -destination "id=$udid" -derivedDataPath "$work/Derived" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO | tail -n 80
app="$work/Derived/Build/Products/Debug-iphonesimulator/PlantLightMeter.app"
id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$app/Info.plist")
[[ "$id" == com.jaekwang.plantlightmeter ]]
xcrun simctl install "$udid" "$app"
for language in en-US ko; do
  case "$language" in
    en-US) lang=en; locale=en_US ;;
    ko) lang=ko; locale=ko_KR ;;
  esac
  mkdir -p "$work/captures/$language"
  for pair in measurement:01-measurement dli:02-presets-dli history:03-history paywall:04-paywall; do
    scene=${pair%%:*}
    filename=${pair##*:}
    dest="$work/captures/$language/$filename.png"
    xcrun simctl terminate "$udid" "$id" >/dev/null 2>&1 || true
    xcrun simctl launch "$udid" "$id" -screenshotScene "$scene" \
      -AppleLanguages "($lang)" -AppleLocale "$locale"
    sleep 5
    xcrun simctl io "$udid" screenshot --type=png "$dest"
  done
done
swift scripts/verify_screenshots.swift "$work/captures"
for language in en-US ko; do
  mkdir -p "$out/$language"
  for file in "$work/captures/$language/"*.png; do
    cp "$file" "$out/$language/"
  done
done
