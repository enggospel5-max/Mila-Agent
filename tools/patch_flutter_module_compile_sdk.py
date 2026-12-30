#!/usr/bin/env python3
"""Set the ephemeral Flutter add-to-app Android library compile SDK to API 37.

Flutter regenerates flutter_module/.android during bootstrap/pub get, so this
patch runs in CI after generation and is intentionally not applied to a
checked-in .android directory.
"""
from __future__ import annotations

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
GENERATED = ROOT / "flutter_module" / ".android"

def fail(message: str) -> None:
    print("FAIL: " + message, file=sys.stderr)
    raise SystemExit(1)

if not GENERATED.is_dir():
    fail("Flutter module has not been bootstrapped: " + str(GENERATED))

gradle_files = sorted(
    path for path in GENERATED.rglob("*")
    if path.is_file() and (path.name.endswith(".gradle") or path.name.endswith(".gradle.kts"))
)
patterns = (
    re.compile(r"(?m)^(\s*compileSdkVersion\s+)flutter\.compileSdkVersion(\s*(?://.*)?)$"),
    re.compile(r"(?m)^(\s*compileSdk\s*=\s*)flutter\.compileSdkVersion(\s*(?://.*)?)$"),
    re.compile(r"(?m)^(\s*compileSdk\s+)flutter\.compileSdkVersion(\s*(?://.*)?)$"),
)
changed: list[Path] = []
for path in gradle_files:
    source = path.read_text(encoding="utf-8")
    patched = source
    for pattern in patterns:
        patched, _ = pattern.subn(r"\g<1>37\g<2>", patched)
    if patched != source:
        path.write_text(patched, encoding="utf-8")
        changed.append(path)

if not changed:
    inspected = ", ".join(str(path.relative_to(GENERATED)) for path in gradle_files[:20])
    fail("No generated compileSdkVersion flutter.compileSdkVersion declaration found. Inspected: " + inspected)

for path in changed:
    source = path.read_text(encoding="utf-8")
    if re.search(r"(?m)^\s*compileSdk(?:Version)?\s*(?:=\s*)?flutter\.compileSdkVersion", source):
        fail("Flutter compile SDK placeholder remains in " + str(path.relative_to(ROOT)))
    if not re.search(r"(?m)^\s*compileSdk(?:Version)?\s*(?:=\s*)?37\b", source):
        fail("Could not verify API 37 compile SDK in " + str(path.relative_to(ROOT)))

print("PASS: Flutter add-to-app Android libraries compile against API 37.")
for path in changed:
    print("  " + str(path.relative_to(ROOT)))
