"""Print the UDID of the simulator CI should use: an iPhone 17 Pro on the newest iOS
runtime if the runner has one, else the newest available iPhone. Reads
`xcrun simctl list devices available -j` on stdin."""
import json
import re
import sys


def runtime_version(key):
    match = re.search(r"iOS-(\d+)-(\d+)", key)
    return (int(match.group(1)), int(match.group(2))) if match else None


def main():
    devices = json.load(sys.stdin)["devices"]
    candidates = []
    for runtime, entries in devices.items():
        version = runtime_version(runtime)
        if version is None:
            continue
        for device in entries:
            name = device.get("name", "")
            if device.get("isAvailable") and name.startswith("iPhone"):
                candidates.append((name == "iPhone 17 Pro", version, name, device["udid"]))
    if not candidates:
        sys.exit("no available iPhone simulator on this runner")
    candidates.sort(key=lambda c: (c[0], c[1], c[2]))
    print(candidates[-1][3])


if __name__ == "__main__":
    main()
