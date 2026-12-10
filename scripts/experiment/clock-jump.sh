#!/bin/bash
# EXPERIMENT ONLY, never merged. Runs the Debug app in a simulator with a one-hour countdown and
# moves the Mac's wall clock forward under it, the way a device's wall clock moves on while its
# uptime clock stands still in sleep. The app logs what every tick of its TimelineViews was
# handed against the real clock (TickLog). GitHub-hosted runners only: it sets the system date.
set -uo pipefail

out=build/screenshots/experiment
mkdir -p "$out"
log=/tmp/ticks.log
: > "$log"

udid=$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    m = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)", runtime)
    pads = [d for d in devices if d["name"].startswith("iPad")]
    if m and pads:
        key = (int(m.group(1)), int(m.group(2)))
        if best is None or key > best[0]:
            best = (key, pads[0])
print(best[1]["name"], best[0], file=sys.stderr)
print(best[1]["udid"])
')
echo "simulator $udid"

set -e
xcodegen generate
set -o pipefail
xcodebuild build -project StageTimer.xcodeproj -scheme StageTimer -configuration Debug \
    -destination "platform=iOS Simulator,id=$udid" -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO POSTHOG_API_KEY= | xcbeautify --quiet || exit 1
app=$(find build/DerivedData/Build/Products -maxdepth 2 -name 'StageTimer.app' | head -1)
echo "app $app"

xcrun simctl boot "$udid" || true
xcrun simctl bootstatus "$udid" -b
xcrun simctl install "$udid" "$app"
set +e

mark() { printf 'real=%.3f MARK %s\n' "$(python3 -c 'import time; print(time.time())')" "$1" | tee -a "$log"; }
shot() { xcrun simctl io "$udid" screenshot "$out/$1.png" >/dev/null 2>&1; mark "screenshot $1"; }
jump() {
    # date's format is [[[mm]dd]HH]MM[[cc]yy][.ss]
    sudo date -u "$(date -u -v"$1" +%m%d%H%M%Y.%S)" >/dev/null
    mark "wall clock moved $1"
}
menu() {
    osascript -e 'tell application "System Events" to set frontmost of process "Simulator" to true' \
        -e 'delay 0.5' \
        -e "tell application \"System Events\" to tell process \"Simulator\" to click menu item \"$1\" of menu 1 of menu bar item \"Device\" of menu bar 1" 2>&1 | tail -2
    mark "Simulator menu Device > $1"
}

xcrun simctl list runtimes
sim="$(xcode-select -p)/Applications/Simulator.app"
ls -d "$sim"
open "$sim" --args -CurrentDeviceUDID "$udid"
sleep 15
osascript -e 'tell application "System Events" to get name of every process whose background only is false' 2>&1 | tail -2
osascript -e 'tell application "System Events" to tell process "Simulator" to get name of every menu item of menu 1 of menu bar item "Device" of menu bar 1' 2>&1 | tail -2
sudo systemsetup -setusingnetworktime off 2>&1 | tail -1
mark "launching"
SIMCTL_CHILD_TICK_LOG="$log" xcrun simctl launch "$udid" dev.bence.stagetimer -demo 3600 -nowindow
sleep 25
shot 0-running

mark "D: lock the device, clock +10 min, unlock"
menu Lock
sleep 8
shot 1-locked
jump +10M
sleep 6
menu Home
sleep 4
shot 2-woken
menu Home
sleep 8
shot 3-unlocked
sleep 10
shot 4-ten-seconds-on

mark "E: clock back 10 min"
jump -10M
sleep 6
shot 5-clock-restored
sudo systemsetup -setusingnetworktime on 2>&1 | tail -1
sudo sntp -sS time.apple.com 2>&1 | tail -1

cp "$log" "$out/ticks.log"
echo "lines: $(wc -l < "$log")"
echo "---- lifecycle and marks, with the ticks before and after each ----"
grep -n -B2 -A3 'MARK\|LIFECYCLE' "$log" | cut -c1-200
echo "---- one face tick a second ----"
grep ' face ' "$log" | awk '{ split($1, a, "="); s = int(a[2]); if (s != last) { print; last = s } }'
echo "---- one summary tick every 2 seconds ----"
grep ' summary' "$log" | awk '{ split($1, a, "="); s = int(a[2] / 2); if (s != last) { print; last = s } }'
