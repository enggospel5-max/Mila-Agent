# Mila Agent 2.8.2 build status

- Source revision: v2.8.2 (versionCode 33)
- Verified source commit: `5c717bf5de09414a612525e6393a9f1c2b6c9320`
- Android package: `com.mila.agent`
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported native ABIs: `armeabi-v7a`, `arm64-v8a`, `x86`, `x86_64`
- GitHub Actions build run `50621210043`: **success** — source validation, host tests, debug/release APK compilation, and Play Store AAB compilation passed.
- Artifact ID: `17363947921`; build artifact uploaded successfully.
- Physical-device / emulator testing: pending.

## Measured v2.8.2 outputs

Sizes are exact file sizes converted to MiB (1 MiB = 1,048,576 bytes).

| Output | Size |
|---|---:|
| Universal debug APK | 46.84 MiB |
| ARM64 debug APK | 18.24 MiB |
| ARMv7 debug APK | 14.16 MiB |
| x86 debug APK | 18.72 MiB |
| x86_64 debug APK | 18.78 MiB |
| Universal release APK (unsigned) | 45.93 MiB |
| ARM64 release APK (unsigned) | 17.33 MiB |
| ARMv7 release APK (unsigned) | 13.25 MiB |
| x86 release APK (unsigned) | 17.81 MiB |
| x86_64 release APK (unsigned) | 17.87 MiB |
| Play Store AAB (unsigned) | 22.59 MiB |

- Debug APKs use Gradle's debug signing configuration and are installable for testing.
- Release APKs and the AAB are unsigned; release distribution requires the owner's signing key.
- The universal APK includes all four ABIs. ABI-specific debug APKs are smaller for architecture-targeted downloads.

## v2.8.2 changes

- Adds an opt-in, local run-result screenshot to each selected automation's history entry.
- Screenshots are saved only when screen capture has already been granted and started by the user.
- Keeps at most 40 run-result screenshot files.
- Retains the v2.8.1 contact photo widget, Android contact picker, dialer confirmation path, Open Contacts action, and four-ABI output.
- The workflow artifact for this run retained its old display label `mila-agent-v2.8.1-release-and-splits`; the APK/AAB contents were built from v2.8.2 (versionCode 33). The workflow now reads the version from Gradle for future artifact names.
