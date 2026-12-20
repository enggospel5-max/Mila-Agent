# AutoClicker+ parity checklist — Mila Agent v2.9.1

This checklist is an implementation audit, not a claim of one-to-one equivalence. The reference is a Flutter/AOT split APK, so the original Dart widget tree and private implementation cannot be reconstructed from its compiled resources alone. Each unresolved item below names the evidence required before it can be implemented without guessing.

## Implemented and source-checked

- [x] 108 unique Mila action types have service handlers; 33 Android XML resources/manifests parse.
- [x] CMmBK archive import preserves the original archive and opaque/unmapped records; imported actions are reviewed before execution.
- [x] Sample folder nesting, success/failure/retry references and source action order are parsed; source jumps without a verified destination remain disabled.
- [x] Per-action `loopCount` is mapped to bounded repeats for 1–100; repeats advance after success and stop on failure.
- [x] Supported button recognition maps text/description/resource-ID priority, package/class filters, bounds, exact/partial matching and result index. OR criteria now traverse fresh accessibility-node copies.
- [x] Imported click `randomOffset` maps to Mila's bounded random pixel offset; source JSON and raw value remain preserved because units are not proven.
- [x] Stop-task actions that explicitly target the task are mapped to Mila stop; unsupported stop targets remain preserved.
- [x] Contact image widget uses Android contact picker, private storage and dialer confirmation.
- [x] Floating controller has run/pause/resume/stop/record/back/recents/settings/launch-app/button-recognition/image-recognition/home/move/mini/close, compact icon-first defaults and state-aware bubble icons.
- [x] Recorder includes tap/hold/swipe/multi-pointer capture and replay, undo/pause/stop controls, elapsed-time and gesture-count display. It does not claim to capture every system-global raw touch event.
- [x] Optional static-image live-wallpaper path opens Android's preview; it never silently changes the wallpaper.
- [x] Native color-picker counterpart: sample color from the local, user-approved screen frame, preview hex and explicitly confirm; temporary screenshot copies are recycled.
- [x] Manual input/choice prompt countdown: visible 30-second timer, input default/first-choice fallback, and 0-second disable setting.
- [x] v2.8.9 Android APK-only CI build passed. v2.9.0 source/XML checks and 13 core runner regressions passed; v2.9.0 APK build and Android 15 x86_64 emulator install/launch smoke passed. v2.9.1 source checks pass locally; Java prompt-policy tests and APK/emulator build are pending CI.

## Partially reproduced — further work required

- [~] Wallpaper keep-alive. The new service draws a selected static image via Android WallpaperService. Reference OEM process-persistence behavior is unknown and not reproduced.
- [~] Button-recognition `isFullRecognize`, variable criteria, non-default `searchType`, mixed color/image criteria and exact source click-index semantics. Some simple button criteria work; undocumented flags remain disabled/preserved.
- [~] `randomOffset` is mapped to Mila's pixel offset. Source sample does not independently establish the original unit or sampling distribution.
- [~] Floating UI and app screens. Core panel roles and states exist, but exact Flutter hierarchy, animation, typography and every screen are not pixel-identical.
- [~] History. Mila records run/action outcomes and filters runs; original Isar query, paging, export and deletion model is not reproduced one-for-one.
- [~] Quick Settings tile. Mila opens the app; original tile-specific state/control behavior is not fully recovered.

## Blocked by missing reference schema or opaque behavior

- [ ] `stopInfo` execution. The only supplied populated sample is `{"type":"count","count":1,"countDown":300}`. Its timing origin, count event, countdown units, reset behavior and action ordering are unknown. Required evidence: additional exported tasks with differing stopInfo values and/or observed source-app behavior.
- [ ] WeChat mini-program action. `miniProgramInfo` is empty in the supplied backup. Required evidence: a real populated export plus field-level meaning and expected navigation result.
- [ ] WeChat notification/task coupling. AOT labels exist but the request schema, notification permission expectations, trigger lifecycle and account semantics are not established. Required evidence: populated export and observed workflow.
- [ ] Twin/clone-app launch (`isLaunchTwinApp`, `appIndex`). The sample requests twin-app launch; standard package launch cannot safely select OEM clone profiles. Required evidence: supported OEM/API contract and test device behavior.
- [ ] `areaClickInfo`, `clickOffsetInfo`, `classNameInfos`, `gesturePoint` and `gestureLineList`. They are empty or unpopulated in the sample. Required evidence: populated CMmBK records and coordinate/time semantics.
- [ ] Variable-backed recognition (`textVariableKeyInfo`, `idVariableKeyInfo`, `descVariableKeyInfo`) and non-default recognition modes. Required evidence: populated export and observed matching results.
- [ ] Exact recorder service semantics outside Accessibility events and the app's cooperative overlay. Required evidence: observed original recording/replay on a device, including cross-app and system-window gestures.
- [ ] Exact Flutter widget tree, app typography and proprietary interaction transitions. Required evidence: screen recordings/screenshots of each original screen and interaction. The compiled AOT APK does not contain a readily reconstructable Dart source tree.

## Runtime checklist

- [x] GitHub APK-only Android build completed successfully.
- [x] MyAndroid free file-manager upload accepted the v2.8.9 x86 debug APK.
- [ ] Upload and attempt the v2.9.0 x86 APK after CI succeeds; prior v2.8.9 guest VNC active-connection endpoint failed with HTTP 404.
- [ ] GitHub Actions Android 15 emulator smoke test for v2.9.1 (workflow includes install, MainActivity launch, foreground-process and crash checks).
- [ ] MyAndroid Android guest installed and launched the APK. Blocker: allocated `mobile=yes` VNC guest has no active connection (HTTP 404), and its canvas remains black.
- [ ] Test on a real Android device or working emulator: accessibility, overlay, media projection, raw gesture path, wallpaper preview, screen color picker and app picker.

Do not mark a partial or blocked row complete merely because the source compiles. Exact parity requires the missing backup fixtures or reproducible runtime observations listed above.
