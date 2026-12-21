#!/usr/bin/env bash
# Check time-based event delivery on a fresh, disposable CI simulator only.
# This script does not sign a build, contact a phone or export calendar data.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${GITHUB_ACTIONS:-}" != true || "${RUNNER_ENVIRONMENT:-}" != github-hosted || "${RUNNER_OS:-}" != macOS ]]; then
  echo "This check requires an ephemeral GitHub-hosted macOS runner." >&2
  exit 2
fi

device="$(xcrun simctl list devices available -j | python3 Scripts/select_simulator.py 'iPhone 17 Pro' 26)"
bundle="com.coldcoffee.miuicalendar"
out="build/delivery"
mkdir -p "$out"
# Refuse to modify an existing installation. The single UI test creates the seed.
xcrun simctl bootstatus "$device" -b
if xcrun simctl get_app_container "$device" "$bundle" data >/dev/null 2>&1; then
  echo "Expected a fresh simulator." >&2
  exit 3
fi
bash Scripts/prepare_icons.sh
TEST_RUNNER_CALENDAR_DISPOSABLE_SIMULATOR=YES xcodebuild test \
  -parallel-testing-enabled NO -project MIUICalendar.xcodeproj -scheme CalendarGestures \
  -configuration Debug -destination "platform=iOS Simulator,id=$device" -derivedDataPath build \
  -only-testing:CalendarUITests/CalendarInteractionTests/testSaveReminderOnDisposableSimulator \
  -resultBundlePath "$PWD/build/delivery.xcresult" >build/delivery-test.log 2>&1 || {
    grep -E "error:|Test Case|skipped|TEST FAILED" build/delivery-test.log | tail -20 || true
    xcrun simctl io "$device" screenshot "$out/test-failure.png" || true
    exit 4
  }
grep -E "Test Case|skipped|TEST SUCCEEDED" build/delivery-test.log | tail -8
xcrun xcresulttool get test-results summary --path build/delivery.xcresult >"$out/summary.json"
xcrun simctl terminate "$device" "$bundle" 2>/dev/null || true
container="$(xcrun simctl get_app_container "$device" "$bundle" data)"

python3 - "$device" "$bundle" "$container" "$out" <<'PY'
from datetime import datetime, timezone
from pathlib import Path
import json
import os
import subprocess
import sys
import time
import uuid

device, bundle, container, folder = sys.argv[1:]
root = Path(container).resolve(strict=True)
out = Path(folder)
base = Path.home() / 'Library/Developer/CoreSimulator/Devices' / device / 'data/Containers/Data/Application'
if root.parent != base.resolve(strict=True):
    raise SystemExit('Unexpected simulator container')
path = root / 'Library/Application Support/MIUICalendar/events.json'
if path.resolve(strict=True) != path or not path.is_file():
    raise SystemExit('No temporary fixture')
probe = json.loads((root / 'tmp/reminder-probe.json').read_text())
if any(probe.get(k) != 'true' for k in ('notificationsAllowed', 'alarmsAllowed', 'notificationPending', 'alarmPending')):
    raise SystemExit('Missing authorization or pending requests')
payload = json.loads(path.read_text())
if payload.get('version') != 1 or len(payload['events']) != 1:
    raise SystemExit('Only the synthetic UI test event is permitted')
seed = payload['events'][0]
if seed.get('title') != 'Reminder probe' or seed.get('delivery') != 'both':
    raise SystemExit('Unexpected test fixture')
(out / 'authorization.json').write_text(json.dumps(probe, indent=2))

def iso(seconds):
    return datetime.fromtimestamp(seconds, timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')

def sim(*args):
    return subprocess.run(['xcrun', 'simctl', *args], check=True, capture_output=True, text=True).stdout.strip()

# A legacy notification with a five-minute lead, an on-time notification and
# an on-time alarm. Keep different due times so banners cannot cover each other.
origin = int(time.time()) + 1
fixtures = [
    ('foreground', '出发前提醒', 22, 5, None),
    ('closed', '取件提醒', 43, 0, None),
    ('alarm', '起身活动', 62, 0, 'alarm'),
]
events, plan, shots = [], [], []
for key, title, offset, minutes, mode in fixtures:
    start = origin + offset + 60 * minutes
    event = dict(seed, id=str(uuid.uuid4()).upper(), title=title, start=iso(start),
                 end=iso(start + 1800), reminderMinutes=minutes, isAllDay=False, repeatRule='none')
    if mode is None:
        event.pop('delivery', None)
    else:
        event['delivery'] = mode
    events.append(event)
    plan.append(dict(key=key, title=title, start=iso(start), leadMinutes=minutes,
                     trigger=iso(origin + offset), mode=mode or 'legacy-notification'))
payload['events'] = events
temp = path.with_suffix('.delivery-test')
with temp.open('x', encoding='utf-8') as stream:
    json.dump(payload, stream, ensure_ascii=False)
os.replace(temp, path)
# Normal launch: neither the ten-second probe nor a test-specific scheduler runs.
result = sim('launch', device, bundle, '-settings.updateIcon', 'YES')
pid = int(result.rsplit(' ', 1)[-1])
record = dict(start=iso(origin), fixtures=plan, screenshots=shots)

def flush():
    (out / 'delivery.json').write_text(json.dumps(record, ensure_ascii=False, indent=2))

def at(offset):
    time.sleep(max(0, origin + offset - time.time()))

def capture(name, offset):
    at(offset)
    before = time.time()
    sim('io', device, 'screenshot', str(out / (name + '.png')))
    shots.append(dict(file=name + '.png', elapsed=round(before-origin, 3), duration=round(time.time()-before, 3)))
    flush()

flush()
capture('calendar', 12)
capture('foreground-before', 20)
capture('foreground', 23.3)
capture('foreground-late', 25)
at(30)
sim('terminate', device, bundle)
at(33)
try:
    os.kill(pid, 0)
except ProcessLookupError:
    record['terminated'] = iso(time.time())
else:
    raise SystemExit('Test app remained active after termination')
capture('home', 37)
capture('closed', 44.4)
capture('closed-late', 46.3)
capture('alarm-before', 60)
capture('alarm', 63.3)
capture('alarm-late', 66)
capture('alarm-final', 71)
print('Saved timestamped simulator screens for comparison. Review the three titles visually.')
PY
