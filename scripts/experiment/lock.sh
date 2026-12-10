#!/bin/bash
# EXPERIMENT ONLY, never merged. Runs UITests/LockExperiment.swift: a one-hour countdown, the
# simulated iPad locked for a minute of real time, then unlocked. No clock is moved.
set -uo pipefail

out=build/screenshots/experiment
mkdir -p "$out"
log=/tmp/ticks.log
: > "$log"

udid=$(xcrun simctl list devices available --json | python3 -c '
import json, re, sys
best = None
for runtime, devices in json.load(sys.stdin)["devices"].items():
    m = re.search(r"SimRuntime\.iOS-(\d+)-(\d+)$", runtime)
    pads = [d for d in devices if d["name"].startswith("iPad")]
    if m and pads:
        key = (int(m.group(1)), int(m.group(2)))
        if best is None or key > best[0]:
            best = (key, pads[0])
print(best[1]["name"], best[0], file=sys.stderr)
print(best[1]["udid"])
')
echo "simulator $udid"

xcodegen generate
set -o pipefail
xcodebuild test -project StageTimer.xcodeproj -scheme LockExperiment \
    -destination "platform=iOS Simulator,id=$udid" -derivedDataPath build/DerivedData \
    CODE_SIGNING_ALLOWED=NO POSTHOG_API_KEY= 2>&1 | xcbeautify --quiet
echo "xcodebuild exit: $?"

cp "$log" "$out/ticks.log"
cp /tmp/exp-shots/*.png "$out/" 2>/dev/null
echo "lines: $(wc -l < "$log")"
echo "---- lifecycle and marks, with the ticks before and after each ----"
grep -n -B2 -A3 'MARK\|LIFECYCLE' "$log" | cut -c1-200
echo "---- one face tick a second ----"
grep ' face ' "$log" | awk '{ split($1, a, "="); s = int(a[2]); if (s != last) { print; last = s } }'
echo "---- one summary tick every 2 seconds ----"
grep ' summary' "$log" | awk '{ split($1, a, "="); s = int(a[2] / 2); if (s != last) { print; last = s } }'
