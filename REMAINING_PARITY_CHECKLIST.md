# AutoClicker+ parity checklist — Mila Agent v2.10.21

This checklist is an implementation audit, not a claim of one-to-one equivalence. The reference is a Flutter/AOT split APK, so the original Dart widget tree and private implementation cannot be reconstructed from its compiled resources alone. Each unresolved item below names the evidence required before it can be implemented without guessing.

## Implemented and source-checked

- [x] 108 unique Mila action types have service handlers; 33 Android XML resources/manifests parse.
- [x] CMmBK archive import preserves the original archive and opaque/unmapped records; imported actions are reviewed before execution.
- [x] Sample folder nesting, success/failure/retry references and source action order are parsed; jumps with a unique UUID target inside the same contiguous task/folder sequence can execute. Empty/ambiguous UUID targets remain disabled; numeric `toIndex` values remain preserved until their semantics are verified.
- [x] Per-action `loopCount` is mapped to bounded repeats for 1–100; repeats advance after success and stop on failure.
- [x] Supported button recognition maps text/description/resource-ID priority, package/class filters, bounds, exact/partial matching and result index. OR criteria now traverse fresh accessibility-node copies.
- [x] Observed imported `clickType` values `click`, `double` and `longPress` map to tap, double-tap and long-press runners; long-press uses source-normalized coordinates.
- [x] Imported `copyText` actions preserve `inputViewIndex`; the runner focuses the corresponding editable-node index before pasting.
- [x] Imported `copyText` paste groups marked `isRandom=true` can select among multiple text items; non-random multi-item, variable-backed and random clipboard variants remain review-only.
- [x] Imported click `randomOffset` maps to Mila's bounded random pixel offset; source JSON and raw value remain preserved because units are not proven.
- [x] Stop-task actions that explicitly target the task are mapped to Mila stop; unsupported stop targets remain preserved.
- [x] Contact image widget uses Android contact picker, private storage and dialer confirmation.
- [x] Floating controller now uses reference-derived Normal, Running and Recording states; Normal exposes Close, Mini, Run, Record and Settings, active runs expose Pause/Resume and Stop, and recording retains a separate Undo/Pause/Stop capture toolbar. Secondary navigation, app launch, recognition, clock and panel lock controls remain in More.
- [x] Recorder includes tap/hold/swipe/multi-pointer capture and replay, undo/pause/stop controls, elapsed-time and gesture-count display. It does not claim to capture every system-global raw touch event. Stationary single-pointer recordings become native tap/long-press actions; stationary multi-pointer taps become native multi-tap actions with per-finger timing; moving paths and longer multi-finger holds remain multi-swipe.
- [x] Optional static-image live-wallpaper path opens Android's preview; it never silently changes the wallpaper.
- [x] Native color-picker counterpart: sample color from the local, user-approved screen frame, preview hex and explicitly confirm; temporary screenshot copies are recycled.
- [x] Manual input/choice prompt countdown: visible 30-second timer, input default/first-choice fallback, and 0-second disable setting.
- [x] Recognition-area picker supports draw, move, eight resize handles, clear and screen-bound clamping; pure-Java geometry tests added.
- [x] Separate button/text and image/color/OCR selected-action batch editors; imported OR-button criteria, result index and screen-region application are included.
- [x] User-created typed multi-variable assignments and choice/random-list options have structured visual editors; named option source and output variable are distinct.
- [x] v2.8.9 Android APK-only CI build passed. v2.9.0 and v2.9.1 APK builds, Java host checks and Android 15 x86_64 emulator install/launch smoke passed.

## Partially reproduced — further work required

- [~] Wallpaper keep-alive. The new service draws a selected static image via Android WallpaperService. Reference OEM process-persistence behavior is unknown and not reproduced.
- [~] Button-recognition `isFullRecognize`, variable criteria, non-default `searchType`, mixed color/image criteria and exact source click-index semantics. Some simple button criteria work; undocumented flags remain disabled/preserved.
- [~] `randomOffset` is mapped to Mila's pixel offset. Source sample does not independently establish the original unit or sampling distribution.
- [~] Source click `isRandomData` and `clickOffsetInfo` payloads; unknown click types remain disabled until populated examples establish the random-coordinate and anchor behavior.
- [~] Floating UI and app screens. Panel state roles and the consumer home/navigation are now based on decoded reference resources; exact Flutter hierarchy, animation, typography and proprietary transitions remain unavailable from the AOT APK. Runtime interaction still requires API-matrix and physical-device verification.
- [~] History. Mila records run/action outcomes and filters runs; original Isar query, paging, export and deletion model is not reproduced one-for-one.
- [~] Quick Settings tile. Mila opens the app; original tile-specific state/control behavior is not fully recovered.

## Partially reproduced — runtime order verification required

- [~] Imported text-group `inputViewIndex` is applied as a zero-based editable-node index. The source record proves the stored value and paste intent, but the original app's exact ordering of editable controls versus Android accessibility traversal still requires a real-device comparison.

## Blocked by missing reference schema or opaque behavior

- [ ] `stopInfo` execution. The only supplied populated sample is `{"type":"count","count":1,"countDown":300}`. Its timing origin, count event, countdown units, reset behavior and action ordering are unknown. Required evidence: additional exported tasks with differing stopInfo values and/or observed source-app behavior.
- [ ] Imported `setVariableBatchInfo` and `setVariableInfoChoiceDialogInfo` source payload mapping. The supplied CMmBK leaves both empty; Mila now has independent user-created visual editors using its existing schema, but source payload import awaits populated fixtures.
- [ ] WeChat mini-program action. `miniProgramInfo` is empty in the supplied backup. Required evidence: a real populated export plus field-level meaning and expected navigation result.
- [ ] WeChat notification/task coupling. AOT labels exist but the request schema, notification permission expectations, trigger lifecycle and account semantics are not established. Required evidence: populated export and observed workflow.
- [ ] Twin/clone-app launch (`isLaunchTwinApp`, `appIndex`). The sample requests twin-app launch; standard package launch cannot safely select OEM clone profiles. Required evidence: supported OEM/API contract and test device behavior.
- [ ] `areaClickInfo`, `clickOffsetInfo`, `classNameInfos`, `gesturePoint` and `gestureLineList`. They are empty or unpopulated in the sample. Required evidence: populated CMmBK records and coordinate/time semantics.
- [ ] Randomized click coordinate mode (`isRandomData`) and anchored click offsets (`clickOffsetInfo`). Required evidence: populated records and observed source execution to establish the actual random bounds/anchor semantics.
- [ ] Variable-backed recognition (`textVariableKeyInfo`, `idVariableKeyInfo`, `descVariableKeyInfo`) and non-default recognition modes. Required evidence: populated export and observed matching results.
- [ ] Exact recorder service semantics outside Accessibility events and the app's cooperative overlay. Required evidence: observed original recording/replay on a device, including cross-app and system-window gestures.
- [ ] Exact Flutter widget tree, app typography and proprietary interaction transitions. Required evidence: screen recordings/screenshots of each original screen and interaction. The compiled AOT APK does not contain a readily reconstructable Dart source tree.

## v2.10.21 product-spec shell

- [x] Flutter app shell uses exactly four destinations: Home, Automation, AI Chat and Settings.
- [x] Home is an overview page; run/record controls are hidden from Home task cards. Tapping a recent task title opens the shared editor.
- [x] Automation provides task search, all/favourites filters, custom/name/priority/favourites sort modes, task creation, quick-clicker entry, and access to folders/schedules, history, backup/import-export and the daily checklist.
- [x] A contextual question-mark guide gives a short visual, step-by-step guide for each of the four destinations.
- [x] AI Chat uses the shared task model and action catalogue, optional HTTPS configuration, Android Keystore-backed token storage, type validation, and review in the same editor. Missing visual targets are marked for selection and their steps remain disabled.
- [~] The Flutter widget tests cover the four tabs, overview-only Home, Automation entry points, unconfigured AI state, Settings/permissions/About and the contextual guide. The latest GitHub Actions run must complete before these are recorded as passing on this exact commit.
- [~] Accessibility overlay/picker lifecycle is checked through native overlay logs because the Flutter overlay is a separate Android accessibility window; emulator drag/resize/confirm and real-device touch behavior still require runtime validation.
- [ ] API 30/32/35/37 emulator matrix and ABI-specific APK builds for v2.10.20. Do not mark complete until the current Actions workflow and each smoke result finish.

## v2.10.21 saved text-group behaviour

- [x] Each non-empty imported or manually saved line is stored as its own message; blank/whitespace-only lines are discarded.
- [x] Every Paste action inserts one message; legacy paste-all action records use the same one-message rule.
- [x] Sequential Paste actions using one saved group in the same task share a persistent cursor across intervening actions.
- [x] Random chooses one saved message; Jump N skips N items before each insertion (Jump 1 starts at message 2 and continues 4, 6, 8 …).
- [x] Cursor advances only after success or an explicitly enabled skip-on-failure.
- [~] Full 500-item progress UI and end-to-end interruption/resume acceptance remain to be verified on the emulator.

## Runtime checklist

- [x] GitHub APK-only Android build completed successfully.
- [x] MyAndroid free file-manager upload accepted the v2.8.9 x86 debug APK.
- [x] Upload v2.9.1 x86 debug APK to MyAndroid free file manager as `milaagentv291x86.apk` (19,667,336 bytes).
- [x] GitHub Actions Android 15 emulator smoke test for v2.9.1: split APK installed, MainActivity resumed, process remained alive and no Mila fatal exception was recorded.
- [ ] MyAndroid Android guest installed and launched the APK. Blocker: allocated `mobile=yes` VNC guest exposes its protocol but the active-connection endpoint returns HTTP 404; the Android canvas stays black.
- [ ] Test on a real Android device or working emulator: button/image recognition batch dialogs, drag/move/resize recognition-area gestures, accessibility matching, MediaProjection, raw gesture path, wallpaper preview, screen color picker and app picker.

Do not mark a partial or blocked row complete merely because the source compiles. Exact parity requires the missing backup fixtures or reproducible runtime observations listed above.


## v2.10.15 cross-device verification
- [x] ARMv7, ARM64, x86 and x86_64 ABI APKs are configured; universal APK output is disabled.
- [x] All five OCR model packages remain bundled and offline-capable.
- [x] Preview and release builds enable R8 and resource shrinking.
- [ ] Confirm exact per-ABI sizes and API 35 x86_64 / API 24 x86 emulator smoke results in the v2.10.15 Actions run.


## v2.10.6 imported text-group selection

- The reference `textGroupInfo` exposes an explicit `isRandom` field, and Mila's existing paste-group runner supports the `match_index = -1` random-item sentinel. Those two verified code paths are now connected for multi-item paste groups only when `isRandom=true`.
- Non-random multi-item order, variable-backed entries and random clipboard selection remain preserved but unexecuted because the supplied fixture does not establish their selection semantics.
- Nine pure-Java host checks cover supported and rejected combinations. This does not replace WeChat/OEM editable-field runtime testing.


## v2.10.7 scoped jump import

- A source jump is mapped to Mila's existing `jump` runner only when a non-empty UUID resolves uniquely inside the exact same task/folder sibling sequence used to build the local steps.
- Before enabling a jump, the sibling indices must be contiguous from zero and UUIDs must be unique. Numeric `toIndex` is retained verbatim but not interpreted because the supplied backup does not establish whether it is local or global. Cross-task, cross-folder, empty, duplicate or gapped UUID destinations remain preserved and disabled.
- The supplied AutoClicker+ sample's 12 jump records have empty `toUUID` and null `toIndex`, so all 12 remain review-only. Ten host-policy checks cover future populated exports.


## v2.10.8 recorded gesture classification

- The recorder measures the greatest displacement from the initial touch point. One-pointer gestures that stay within Android's configured touch slop become `tap` or `long_press`; the long-press threshold is the greater of the platform timeout and Mila's 650ms execution minimum.
- A moving one-pointer gesture or any two-to-ten pointer gesture remains a multi-swipe with its original sampled point paths, pointer offsets, durations and source display dimensions. The path data is retained in the action JSON and remains available to gesture preview and the capture replay callback.
- Ten pure-Java policy tests cover touch-slop boundaries, tap/hold threshold, invalid values and multi-pointer preservation. Full recorder input/IME/system-navigation testing still requires interactive Android device validation.


## v2.10.9 recorded multi-touch tap classification

- The recorder uses each pointer's own hold duration and Android's platform long-press timeout. A stationary one-pointer touch becomes a tap or long press; a stationary multi-pointer gesture becomes `multi_tap` only when all pointers remain below the long-press threshold.
- `multi_tap` retains the original per-finger `down_ms`, `duration_ms`, first point and source screen dimensions. The runner scales coordinates and replays each stroke with its own start offset and duration. The action preview renders every captured tap point.
- Moving gestures and longer multi-finger holds remain full `multi_swipe` paths; no captured point arrays are flattened. Thirteen host checks cover the policy. Interactive Android gesture validation remains separate from CI's install/launch smoke.


## v2.10.10 shared recognition-resource groups

- The shared-task package carries group labels plus each resource's own `asset_group`. Mila now trims names, compares case-insensitively using `Locale.ROOT`, keeps the first display spelling, guarantees one `Default` group first, and writes the normalized name set back to local storage.
- Each imported resource reuses the existing canonical group spelling. Repeated shared-task imports cannot create multiple labels such as `Cards`, `cards` and ` cards `.
- Thirteen pure-Java host tests cover group normalization and idempotent merges. Android build and emulator smoke are still required for storage/UI integration.


## v2.10.11 visual action-builder preview

- The builder's Preview selected action dialog now shows a phone-screen canvas plus a selectable settings summary. Coordinate actions display taps, swipes, multi-touch points/paths and area-click bounds. Image/color/OCR/text/button/accessibility recognition actions display their selected search rectangle or full-screen search boundary.
- Multi-touch preview reuses the builder's current point/path parsers. Visual preview is a local configuration illustration only; it does not run the action, capture the screen or request MediaProjection permission.
- Sixteen pure-Java policy tests cover the action categories routed to the preview renderer. Interactive layout rendering still needs device testing beyond the install/launch smoke tests.


## v2.10.12 complete action preview categories

- All 108 action types in `MainActivity.ACTION_TYPES` have exactly one preview category, enforced by source validation. Gesture actions render touch coordinates and paths; visual-recognition, text/accessibility-match and accessibility-node actions render their full-screen or selected target area; non-touch types render a labelled category card.
- The categories distinguish Android system controls, app navigation, logic flow, variables/counters, text/clipboard, user interactions, timers, notifications, network actions, task control and preserved unsupported imports. Preview remains non-executing.
- The category policy is tied directly to the current action catalogue; adding a new action without an explicit preview class fails validation.


## v2.10.13 preview labels and CI timeout

- Recognition banner labels now distinguish visual recognition, text/accessibility match and node-specific actions so the title does not misidentify a node lookup as OCR/image recognition.
- Online recognition's editor preview includes the same visual-recognition settings as the offline image/color/OCR actions.
- GitHub's Android build job now has an enforced 30-minute timeout. The preceding v2.10.12 run completed source and host validation but stalled during the Gradle build; the next run will be bounded and will replace that stuck in-progress run via the branch concurrency setting.


## v2.10.14 run-history paging

- History now builds a maximum of 50 result rows per render. The existing in-memory history remains newest-first and bounded; only matching rows inside the current visible limit are added to the view tree.
- Search submissions and outcome-filter changes reset the visible limit to 50. Load more increases the limit by 50 and clamps to the available match count. Search matching and action-detail navigation are unchanged.
- Sixteen pure-Java host checks cover empty/small/large lists, final-page clamping, repeated pages, negative values and integer-overflow safety. Android history-screen scroll/interaction still needs device testing.


## v2.10.15 callback initialization

- The Load more click handler now invokes the history renderer through a `Runnable[]` reference assigned after renderer creation. This avoids a Java definite-assignment error while keeping the callback idle until the first page has rendered and the reference has been initialized.
