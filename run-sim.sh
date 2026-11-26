#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# `--ipad` usa un simulador de iPad; el resto de argumentos pasa a la app.
sim_name="Eminus · prueba"
sim_type=com.apple.CoreSimulator.SimDeviceType.iPhone-17
args=()
for arg in "$@"; do
    if [ "$arg" = "--ipad" ]; then
        sim_name="Eminus · iPad"
        sim_type=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
types = [t["identifier"] for t in json.load(sys.stdin)["devicetypes"] if "iPad-Pro-11-inch" in t["identifier"] or "iPad-Air-11-inch" in t["identifier"]]
print(types[0] if types else "")')
    else
        args+=("$arg")
    fi
done

sim_id=$(SIM_NAME="$sim_name" xcrun simctl list devices available -j | SIM_NAME="$sim_name" python3 -c '
import json, os, sys
print(next((d["udid"] for group in json.load(sys.stdin)["devices"].values() for d in group if d["name"] == os.environ["SIM_NAME"]), ""))')

if [ -z "$sim_id" ]; then
    runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
print(next((r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and r["name"].startswith("iOS ") and int(r["version"].split(".")[0]) >= 26), ""))')
    if [ -z "$runtime" ]; then
        echo "Instala un simulador iOS 26 o posterior desde Xcode > Settings > Components."
        exit 1
    fi
    sim_id=$(xcrun simctl create "$sim_name" "$sim_type" "$runtime")
fi

xcrun simctl boot "$sim_id" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$sim_id" -b
xcodegen generate --spec project.yml
xcodebuild -project Eminus.xcodeproj -scheme Eminus -configuration Debug \
    -destination "platform=iOS Simulator,id=$sim_id" -derivedDataPath build build -quiet
xcrun simctl install "$sim_id" build/Build/Products/Debug-iphonesimulator/Eminus.app
xcrun simctl launch --terminate-running-process "$sim_id" mx.hiram.EminusGlass.Experiment ${args[@]+"${args[@]}"}
xcode_developer=$(xcode-select -p)
if [ -d "$xcode_developer/../Applications/DeviceHub.app" ]; then
    open -a "$xcode_developer/../Applications/DeviceHub.app"
    echo "En Device Hub, selecciona $sim_name."
else
    open -a "$xcode_developer/Applications/Simulator.app" --args -CurrentDeviceUDID "$sim_id"
fi
