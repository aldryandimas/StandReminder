"""Checks every language file against en-US.json: valid JSON, no unknown keys,
same {placeholders}, and (for full languages) no missing keys.

Run:  python3 -I tools/check_translations.py
"""
import json
import re
import sys
from pathlib import Path

folder = Path(__file__).resolve().parent.parent / "translations"
english = json.loads((folder / "en-US.json").read_text(encoding="utf-8"))
metadata_keys = {"_name", "_locale", "_fallback"}
problems = []

for path in sorted(folder.glob("*.json")):
    data = json.loads(path.read_text(encoding="utf-8"))
    for required in ("_name", "_locale"):
        if required not in data:
            problems.append(f"{path.name}: missing {required}")
    if data.get("_locale") != path.stem:
        problems.append(f"{path.name}: _locale must equal the file name")
    is_partial = "_fallback" in data  # partial files may leave keys out and use the fallback
    for key, value in data.items():
        if key in metadata_keys:
            continue
        if key not in english:
            problems.append(f"{path.name}: unknown key {key}")
        elif sorted(re.findall(r"\{\w+\}", value)) != sorted(re.findall(r"\{\w+\}", english[key])):
            problems.append(f"{path.name}: placeholders differ in {key}")
    if not is_partial:
        for key in english:
            if key not in data:
                problems.append(f"{path.name}: missing key {key}")

print("\n".join(problems) if problems else "all translation files are OK")
sys.exit(1 if problems else 0)
