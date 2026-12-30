#!/usr/bin/env python3
"""Adapt dynamic_color's Android Gradle script for Mila's Flutter add-to-app host.

The upstream plugin reads flutter.compileSdkVersion from a Flutter Gradle
extension that is not exposed to plugin subprojects in this add-to-app layout.
Mila pins the host compile SDK and disables AGP built-in Kotlin for compatibility
with older Flutter plugins, so this idempotently applies the external Kotlin
plugin and uses the host's SDK level.
"""
from __future__ import annotations

import os
from pathlib import Path
import sys


def fail(message: str) -> None:
    print("FAIL: " + message, file=sys.stderr)
    raise SystemExit(1)


cache = Path(os.environ.get("PUB_CACHE", Path.home() / ".pub-cache"))
candidates = sorted(cache.glob("hosted/pub.dev/dynamic_color-2.1.0/android/build.gradle.kts"))
if len(candidates) != 1:
    fail(
        "Expected one cached dynamic_color 2.1.0 Android Gradle script under "
        + str(cache)
        + "; found "
        + str(len(candidates))
    )

path = candidates[0]
source = path.read_text(encoding="utf-8")
source = source.replace(
    '        classpath("com.android.tools.build:gradle:8.13.1")\n',
    "",
)
source = source.replace(
    "compileSdk = flutter.compileSdkVersion",
    "compileSdk = 37",
)
source = source.replace(
    """val agpMajor = com.android.Version.ANDROID_GRADLE_PLUGIN_VERSION.substringBefore('.').toInt()

if (agpMajor < 9) {
    apply(plugin = "org.jetbrains.kotlin.android")
}
""",
    'apply(plugin = "org.jetbrains.kotlin.android")\n',
)
if "compileSdk = flutter.compileSdkVersion" in source:
    fail("dynamic_color still references the missing Flutter Gradle extension")
if "compileSdk = 37" not in source:
    fail("dynamic_color compile SDK was not pinned to host SDK 37")
if 'apply(plugin = "org.jetbrains.kotlin.android")' not in source:
    fail("dynamic_color Kotlin plugin was not enabled for the add-to-app host")
if 'classpath("com.android.tools.build:gradle:8.13.1")' in source:
    fail("dynamic_color still injects its mismatched AGP 8.13.1 buildscript")
path.write_text(source, encoding="utf-8")
print("PASS: Patched cached dynamic_color 2.1.0 for Mila's add-to-app host.")
