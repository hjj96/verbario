#!/bin/bash
# storeshots.sh — the App Store's pictures of the app, taken on simulators at the sizes the store asks for: a 6.9-inch
# iPhone (1320 x 2868, the "iPhone NN Pro Max") and a 13-inch iPad (2064 x 2752, the "iPad Pro 13-inch"), portrait.
# On a Mac with Xcode and those simulators:
#   niti/native/tools/storeshots.sh OUTDIR [Niti.app]
# Without an app it is built first (for the simulator, into OUTDIR/build). The pictures land in OUTDIR/iphone and
# OUTDIR/ipad. Each is the title of the first scene, the programme, or a moment of a level's own solution: the app
# plays it and stops the world at a time of its clock (-NitiDemo solve -NitiHold T, see App/Niti/Demo.swift), so the
# same moment is taken on every run. A simulator's first boot takes minutes; a picture still black (the app not drawn
# yet) is taken again.
set -euo pipefail
OUT=${1:?usage: storeshots.sh OUTDIR [Niti.app]}
APP=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
TMPD=$(mktemp -d)
trap 'rm -rf "$TMPD"' EXIT
mkdir -p "$OUT"
if [ -z "$APP" ]; then
  xcodebuild build -project "$HERE/../App/Niti.xcodeproj" -scheme Niti -configuration Release \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath "$OUT/build" CODE_SIGNING_ALLOWED=NO -quiet
  APP="$OUT/build/Build/Products/Release-iphonesimulator/Niti.app"
fi
BID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")

# the simulator of the newest iOS whose name matches
device() {
  xcrun simctl list devices available --json | python3 -c '
import json, re, sys
pat, best = re.compile(sys.argv[1]), ""
def ver(rt):
    m = re.search(r"iOS-(\d+)-(\d+)", rt)
    return (int(m.group(1)), int(m.group(2))) if m else (0, 0)
devs = json.load(sys.stdin)["devices"]
for rt in sorted(devs, key=ver):
    if "iOS" in rt:
        for d in devs[rt]:
            if pat.search(d["name"]):
                best = d["udid"]
print(best)' "$1"
}

# how much light a picture has: the mean of its colour channels, 0 to 255, on a copy 64 pixels high, uncompressed (a
# BMP; an alpha channel, 255 throughout, is left out whatever its place). A frame the app has not drawn yet is 0; the
# darkest of these pictures is above 2.
light() {
  sips -Z 64 -s format bmp "$1" --out "$TMPD/light.bmp" >/dev/null
  python3 -c '
import struct, sys
b = open(sys.argv[1], "rb").read()
off, bpp = struct.unpack_from("<I", b, 10)[0], struct.unpack_from("<H", b, 28)[0] // 8
px = b[off:]
n = len(px) // bpp
cols = [px[c::bpp][:n] for c in range(bpp)]
cols = [c for c in cols if not (bpp == 4 and min(c) == 255)]
print("%.1f" % (sum(map(sum, cols)) / max(1, sum(map(len, cols)))))' "$TMPD/light.bmp"
}

# name | seconds to wait after the launch | launch arguments
SOLVE="-NitiFresh YES -NitiNoIntro YES -NitiDemo solve"
SHOTS=(
  "1-title|6|-NitiFresh YES -NitiLevel 0"
  "2-dark|5|$SOLVE -NitiLevel 96 -NitiHold 1.2"
  "3-wheel|5|$SOLVE -NitiLevel 66 -NitiHold 1.6"
  "4-hand|5|$SOLVE -NitiLevel 108 -NitiHold 1.6"
  "5-water|6|$SOLVE -NitiLevel 74 -NitiHold 2.4"
  "6-wind|5|$SOLVE -NitiLevel 50 -NitiHold 1.4"
  "7-finale|5|$SOLVE -NitiLevel 119 -NitiHold 2.2"
  "8-programme|4|-NitiFresh YES -NitiSeed YES -NitiLevel 13 -NitiMenu YES"
)

for spec in "iphone|^iPhone [0-9]+ Pro Max$" "ipad|^iPad Pro 13-inch"; do
  kind=${spec%%|*}; pat=${spec#*|}
  UDID=$(device "$pat")
  if [ -z "$UDID" ]; then echo "storeshots: no $kind simulator (a name like /$pat/)" >&2; continue; fi
  echo "  $(date +%T) $kind: booting $UDID"
  xcrun simctl boot "$UDID" 2>/dev/null || true
  xcrun simctl bootstatus "$UDID" -b >/dev/null
  echo "  $(date +%T) $kind: booted"
  # the app hides the status bar; should it show, it shows as Apple's own pictures have it
  xcrun simctl status_bar "$UDID" override --time 9:41 --batteryState charged --batteryLevel 100 \
    --wifiBars 3 --cellularMode active --cellularBars 4 2>/dev/null || true
  xcrun simctl install "$UDID" "$APP"
  mkdir -p "$OUT/$kind"
  # the app's first launch on a simulator just booted is slow (its caches filled, the shaders compiled): a launch to
  # warm it up, not taken
  xcrun simctl launch "$UDID" "$BID" -NitiFresh YES -NitiNoIntro YES -NitiLevel 0 >/dev/null
  sleep 15
  echo "  $(date +%T) $kind: installed, warmed up"
  for s in "${SHOTS[@]}"; do
    IFS='|' read -r name wait args <<< "$s"
    f="$OUT/$kind/$name.png"
    xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
    # shellcheck disable=SC2086
    xcrun simctl launch "$UDID" "$BID" $args >/dev/null
    sleep "$wait"
    for try in 1 2 3 4; do
      xcrun simctl io "$UDID" screenshot "$f" >/dev/null 2>&1 || true
      l=$(light "$f" 2>/dev/null || echo 0)
      [ "${l%.*}" -ge 1 ] && break
      sleep 3
    done
    echo "  $(date +%T) $kind $name: light $l, try $try"
    if [ "${l%.*}" -lt 1 ]; then echo "storeshots: $kind $name is still black" >&2; fi
  done
  xcrun simctl terminate "$UDID" "$BID" 2>/dev/null || true
  size=$(sips -g pixelWidth -g pixelHeight "$OUT/$kind/1-title.png" | awk '/pixel/ { printf "%s%s", s, $2; s = " x " }')
  name=$(xcrun simctl list devices --json | python3 -c 'import json, sys; u = sys.argv[1]
print(next((d["name"] for r in json.load(sys.stdin)["devices"].values() for d in r if d["udid"] == u), u))' "$UDID")
  echo "storeshots: $kind, $name: ${#SHOTS[@]} pictures of $size in $OUT/$kind"
  xcrun simctl shutdown "$UDID" 2>/dev/null || true
done
