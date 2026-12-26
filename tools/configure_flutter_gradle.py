#!/usr/bin/env python3
"""Configure public Maven mirrors for generated Flutter Android Gradle files."""
from pathlib import Path
import sys

root = Path(sys.argv[1] if len(sys.argv) > 1 else "flutter_module/.android")
if not root.is_dir():
    raise SystemExit(f"Flutter Android project does not exist: {root}")

central_repositories = (
    "maven { url 'https://maven-central-eu.storage-download.googleapis.com/maven2/' }",
    "maven { url 'https://maven-central.storage-download.googleapis.com/maven2/' }",
    "maven { url 'https://maven.aliyun.com/repository/central/' }",
)
central_kts = (
    'maven { url = uri("https://maven-central-eu.storage-download.googleapis.com/maven2/") }',
    'maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }',
    'maven { url = uri("https://maven.aliyun.com/repository/central/") }',
)
plugin_repository = "maven { url 'https://maven.aliyun.com/repository/gradle-plugin/' }"
plugin_repository_kts = 'maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin/") }'

for path in root.rglob("*"):
    if not path.is_file() or not (
        path.name.endswith(".gradle") or path.name.endswith(".gradle.kts")
    ):
        continue
    content = path.read_text(encoding="utf-8")
    if path.name.endswith(".gradle.kts"):
        replacement = "\n        ".join(central_kts)
        content = content.replace("mavenCentral()", replacement)
        content = content.replace(
            "gradlePluginPortal()",
            plugin_repository_kts + "\n        " + "\n        ".join(central_kts) +
            "\n        gradlePluginPortal()",
        )
    else:
        replacement = "\n        ".join(central_repositories)
        content = content.replace("mavenCentral()", replacement)
        content = content.replace(
            "gradlePluginPortal()",
            plugin_repository + "\n        " + replacement + "\n        gradlePluginPortal()",
        )
    if "mavenCentral()" in content:
        raise SystemExit(f"Unmirrored Maven Central declaration remains in {path}")
    path.write_text(content, encoding="utf-8")
print(f"Configured Maven mirrors in {root}")
