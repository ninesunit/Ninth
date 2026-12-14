#!/usr/bin/env python3
"""Regenerates addons-library/index.json from each add-on's manifest.json.
Run after adding or bumping an add-on; the app's add-on store reads this file."""
import json, os
base = os.path.join(os.path.dirname(__file__), "..", "addons-library")
entries = []
for d in sorted(os.listdir(base)):
    m = os.path.join(base, d, "manifest.json")
    if not os.path.isfile(m):
        continue
    j = json.load(open(m))
    files = sorted(f for f in os.listdir(os.path.join(base, d)) if not f.startswith("."))
    entries.append({"id": d, "name": j["name"], "version": j["version"], "description": j.get("description", ""),
                    "permissions": j["permissions"], "files": files})
with open(os.path.join(base, "index.json"), "w") as f:
    json.dump({"version": 1, "addons": entries}, f, indent=2)
    f.write("\n")
print(f"{len(entries)} add-ons indexed")
