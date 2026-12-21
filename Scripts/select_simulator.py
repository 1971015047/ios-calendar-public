"""Select a concrete iPhone simulator by UDID or name, preferring the latest iOS."""
import json
import re
import sys


def choose(devices, requested, minimum_ios=17):
    candidates = []
    for runtime, items in devices.items():
        if ".iOS-" not in runtime:
            continue
        version = tuple(map(int, re.findall(r"\d+", runtime.split(".iOS-")[-1])))
        if version < (minimum_ios,):
            continue
        for item in items:
            if not item.get("isAvailable", True) or "iPhone" not in item.get("deviceTypeIdentifier", item["name"]):
                continue
            match = requested in (item["name"], item["udid"])
            candidates.append((match, version, item["state"] == "Booted", item["name"], item["udid"]))
    if not candidates:
        raise SystemExit(f"No available iPhone simulator with iOS {minimum_ios} or newer.")
    matched, runtime, _, name, udid = max(candidates)
    if not matched:
        print(f"Simulator {requested} unavailable. Using {name}.", file=sys.stderr)
    print(f"Using {name} on iOS {'.'.join(map(str, runtime))} ({udid})", file=sys.stderr)
    return udid


if __name__ == "__main__":
    print(choose(json.load(sys.stdin)["devices"],
                 sys.argv[1] if len(sys.argv) > 1 else "iPhone 17 Pro",
                 int(sys.argv[2]) if len(sys.argv) > 2 else 17))
