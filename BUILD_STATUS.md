# Mila Agent 2.8.1 build status

- Source revision: 2.8.1 (versionCode 32)
- Android package: `com.mila.agent`
- Minimum Android: API 24
- Compile SDK: 35
- Java target: 17
- Supported APK ABI split configuration: `armeabi-v7a`, `arm64-v8a`, `x86`, `x86_64`, plus a universal APK variant
- Host source validator: PASS (`tools/validate_source.py`)
- Core runner semantic tests: PASS (13 host-side cases)
- Reference matcher and repeat-policy checks: PASS (18 matcher cases, 5 repeat-policy cases)
- Android debug/release APK and AAB compilation: pending current GitHub Actions run
- Emulator / physical-device testing: pending

The source now includes the contact-backed 2×2 widget, system contact picker, dialer-only tap path, `Open contacts` action, and class/rectangle-only button matching. No broad contacts permission or direct-call action is added. Host-side checks have passed; this is not yet a claim of device-level testing.
