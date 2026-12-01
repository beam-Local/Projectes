# BeamLocal (formerly "Fast Flow"): session notes (updated 2026-11-22)

This file replaces `FAST_FLOW_NOTES.md` (2026-11-17) and is newer: it wins where they disagree.
The user still has `HANDOFF.md` in the project (product/UI/Play plans there are valid; its engine notes are outdated).
The app was **renamed to BeamLocal** (display name only, see "Rename"). The project folder is still called `Fast Flow`.

## How to work with the user (important)
- The user writes Moroccan Darija in Latin letters with digits (3 = ع, 7 = ح, 9 = ق...) and reads on a phone. Reply in Darija written in **Arabic letters**, short (one phone screen). If asked, answer in Arabic only.
- One step at a time, **one question per reply** (the tappable-options tool is fine). PowerShell commands in code blocks.
- Never say "it works" before the user confirms. Claude has **no Flutter toolchain, no network and no phone**: nothing was compiled by Claude. The user runs `flutter analyze` / builds and pastes the result. Be explicit about what is untested.
- Before replacing files, remind the user to `git commit`. Ask them to **close VS Code** before `Expand-Archive` (otherwise "Access to the path is denied").
- Flutter commands only work in the VS Code terminal. Project path: `C:\Users\m1014\Documents\Codex\2026-10-28\Fast Flow`, git branch `real-engine`.
- **File delivery**: build a zip with the project's folder layout (`lib\...`, `android\app\...`); the user runs
  `Expand-Archive -Path "$HOME\Downloads\<zip>" -DestinationPath "C:\Users\m1014\Documents\Codex\2026-10-28\Fast Flow" -Force` then `flutter analyze`.
  - Each zip must contain **complete files** and say clearly whether it **replaces earlier zips**. The user prefers ONE zip with all pending changes and asks "does this zip contain the previous changes too?". Answer that every time.
  - Download links in the chat **expire** ("This file is no longer available"). Do not delete older output zips when making new ones; tell the user to download immediately.
  - Do NOT ship `AndroidManifest.xml` from the old copy: the user added the app icon (`android:icon="@mipmap/ic_launcher"`) there. Give a manual one-line edit instead.
- The user's taste: popups with an icon (not coloured banners); Back during a transfer goes Home with no popup; no extra UI clutter (they **rejected the empty selection circles**); they want technical internals (engine, SHA-256, etc.) kept out of public legal text; they postpone big things to v2 on purpose.
- The user cannot easily verify code; they trust steps. Keep commands exact. A photo of the screen is often how they report results.
- No memory between chats: the user must upload this file + `HANDOFF.md` + project zips + `git log --oneline -15` + `git status --short`.

## Environment
- Flutter (Dart 3.13.5, recent), AGP 9.1.0, compileSdk 36. **targetSdk = 36 verified** in merged manifests (debug and release). Play requires API 36 for new apps since 2026-08-31.
- Packages: `permission_handler ^12.0.1`, `device_info_plus`, `crypto`, `mobile_scanner`, `photo_manager`, `qr_flutter`, `shared_preferences`. **`url_launcher` is being added** (see "Pending").
- Gradle: `play-services-nearby:19.5.1`, `play-services-location:21.3.0` (only for the "turn on Location" dialog). `isMinifyEnabled = true` in release; `proguard-rules.pro` empty. `ndkVersion 30.0.16248370`.
- `applicationId = "com.fastflow.transfer"` (**permanent after the first Play upload: decision still pending**, see Pending).
- Test phones: Samsung SM-A705FN (Android 11, arm64) and Redmi 8A (Android 10, 32-bit ARM, MIUI, installs through Google Drive). **No Android 12+ device.** GPS must be ON on Android 10/11 or discovery fails.
- Build commands (VS Code terminal):
  - Test APKs: `flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64` -> `build\app\outputs\flutter-apk\app-arm64-v8a-release.apk` (Samsung), `app-armeabi-v7a-release.apk` (Redmi).
  - Play bundle: `flutter build appbundle --release` -> `build\app\outputs\bundle\release\app-release.aab`.
- Typical speed seen: about 9 MB/s with Wi-Fi + GPS on both phones; ~0.5 MB/s means Nearby fell back to Bluetooth.

## Architecture (unchanged from the old notes)
```
Screens -> TransferService -> NearbyTransferService (Dart) -> NearbyNative (channels)
        -> FastFlowNearby.kt -> Google Nearby Connections (Play services)
                             -> TransferForegroundService.kt
Singletons: transferService, activeTransfer, historyRecorder
```
- Strategy `P2P_POINT_TO_POINT`, service id `com.fastflow.transfer`. Messages: `hello`/`hello_ok`, `plan`, `file`, `ack`, `abort`. One file at a time: Kotlin `prepareFile` (size + SHA-256) -> `Payload.fromFile` -> wait SUCCESS -> wait receiver `ack`. Receiver copies once into `filesDir/received/<id>.part` while hashing, then renames, emits `FileReceived`, sends `ack`, publishes to the gallery.
- The protocol logic lives in Dart inside the Activity's Flutter engine, so **swiping the app from recents stops a transfer** (v2).
- Internal identifiers are intentionally **still "fastflow"**: package `com.fastflow.transfer`, channel names, `serviceId`, SharedPreferences keys, class names (`FastFlowNearby`...), FileProvider authority `...fastflow.fileprovider`, `@xml/fastflow_file_paths`. **Do not rename them** (breaks compatibility between phones and the Kotlin/manifest links).

## Rename to BeamLocal (done in `all_updates.zip`, user ran `flutter analyze`: no issues)
- All user-visible strings and Kotlin notification/folder names: "Fast Flow" -> "BeamLocal" (device-name constants `_genericName` and `defaultDeviceName` are both 'BeamLocal', keep them equal). Gallery/Downloads folder is now `BeamLocal` (old received files stay in the old `Fast Flow` folder).
- **Manual step for the user**: in `android\app\src\main\AndroidManifest.xml` change `android:label="Fast Flow"` to `android:label="BeamLocal"` (keep `android:icon`). Status unknown: ask the user to confirm.
- Check that the name BeamLocal is free on Play Store.

## Changes made this session (final behaviour)
**File picker (`features\picker\file_picker_screen.dart`)**
- Tap toggles selection (green check badge on selected items). **No empty circles** (tried, rejected).
- The old "select all across all categories" option was **removed**.
- Long press on an item (photo, video, app, audio) opens a bottom sheet with ONE option: "Select all in this category" / "Deselect all in this category" (`_showBulkSelectionOptions(category)`).
- **Split APKs are blocked** (`_isSplitApp`: app category and `splitApkCount > 0`): tapping one shows a snackbar ("made of several files, install it from Google Play on the other phone"); "select all" in Apps skips them and shows the same message.
- The `.apks` bundle experiment (zip of base + splits in one file, Kotlin `bundleSplitApp`) was **fully removed**. Reasons: the receiver needs SAI, the user's test failed and they do not want to depend on it; sending only `base.apk` also fails to install (WhatsApp "app not installed"). `native_bridge.dart`, `media_scanner_service.dart`, `transfer_file.dart`, `FastFlowNativeBridge.kt` are back to the originals (plus the BeamLocal rename).
**Home history (`features\home\home_screen.dart`)**: size and date in the details line are wrapped by `_ltr()` (U+2066..U+2069) to fix mixed Arabic/Latin ordering ("MB" separated from the number). History shows the last 8; the store keeps 30 (one entry per file).
**Legal texts**: `privacy_policy_screen.dart` and `terms_of_service_screen.dart` rewritten in EN/AR/FR, accurate to the app (device-to-device, no accounts/ads/analytics, permissions explained, history of last 30 + settings stored only on the phone, receive folders, split APK not supported). Deliberately **no technical internals**; only one neutral sentence that the app uses standard Android features (Bluetooth, Wi-Fi) and Google Play services (Google's own policy applies). Contact: **beamlocal.app@outlook.sa** (an Outlook address, because the user could not create a new Gmail: Google's SMS verification kept failing).
**Public pages (GitHub Pages, working, confirmed by the user)**: GitHub account `beam-Local`, repo `BeamLocal` (public, HTML only, NOT the app code). Files at the root: `index.html`, `privacy.html`, `terms.html`, `privacy-ar.html`, `terms-ar.html`. URLs:
- `https://beam-local.github.io/BeamLocal/privacy.html` (this is the URL for the Play Console privacy field)
- `https://beam-local.github.io/BeamLocal/terms.html`, and `privacy-ar.html`, `terms-ar.html`.
- The user uploaded the 5 files; the Arabic ones were just deployed (status "building" in the last screenshot).
**About screen (`features\about\about_screen.dart`)**: tapping Privacy Policy / Terms should open the matching web page in the browser (Arabic page if the app language is Arabic, else English) with `launchUrl(..., LaunchMode.externalApplication)`; if it cannot open, the in-app text screen is the fallback. Delivered in `legal_app_update.zip` (3 files: both legal screens + about screen). **Not yet confirmed applied.**
**Speed idea reverted**: sender-side prefetch (hash the next file while the current one is sent, in `_runSend`) was delivered as `speed_prefetch.zip`; the user said it had problems and ran `git restore`. It is **not in the project**. Do not re-apply without learning what went wrong. The 256 KB hashing buffer was already fine.

## Release preparation (status)
- Upload keystore created: `android\upload-keystore.jks` (alias `upload`, PKCS12; `keytool -list` with the right password worked). `android\key.properties` must contain `storePassword`, `keyPassword`, `keyAlias=upload`, `storeFile=upload-keystore.jks` (`rootProject.file` -> relative to `android\`). **The password inside key.properties was first written wrongly (a pasted `^V`); the user was told to retype it by hand. Not verified until `flutter build appbundle --release` succeeds.** `.gitignore` now excludes `android/key.properties` and `*.jks` (confirmed in `git status`). The user must back up the `.jks` and password outside the PC.
- `pubspec.yaml` version set to `1.0.0+1`.
- A release APK was built and installed: "light and clean" (user), app icon done by the user.
- Last git status seen: modified `.gitignore`, `pubspec.yaml` (then the legal text files). A commit + tag `v1.0.0-rc1` was suggested; unknown if done.

## Open issues / to verify
1. Sending **2 apps** in the release build: both phones said "2 sent" but the user said only one appeared on the receiver (which one varied). A Samsung "My Files" screenshot of `Downloads/Fast Flow` showed both files (`Lite.apks`, `Opera Branding Provider.apk`), so it may be a display/history issue. Not resolved. Ask for the exact place where it is missing (Receive screen list / history / file manager). A debug-vs-release comparison was proposed (R8 suspect).
2. Confirm: `android:label` changed; `legal_app_update.zip` applied + `flutter pub add url_launcher` + `flutter analyze`; Pages Arabic URLs open; `flutter build appbundle --release` succeeds with the real keystore; commit/tag.
3. Test the release build on both phones: send/receive, QR, cancel, split-app message, new name/icon, `BeamLocal` folder.
4. Android 12+ is untested.

## Decisions
- No `MANAGE_EXTERNAL_STORAGE`. System document picker (SAF). Own Kotlin Nearby layer. 4-digit code fallback.
- Split APKs are not sent in v1 (blocked with a clear message). Most Play apps are split, so the Apps tab is limited; in-app install is a v2 item.
- Keep SHA-256 verification (do not remove it to gain speed). Keep the one-sentence mention of Google Play services in the privacy text (Play wants accurate disclosure).
- QR local web, resume, engine-in-service, in-app split install: all **v2**. Do not start v2 before v1 is tested and published; one v2 feature at a time, each tested before the next.
- Policy facts found: Play requires the REQUEST_INSTALL_PACKAGES permission only when sending/receiving app packages and user-initiated install are part of the core functionality, with a Permissions Declaration Form.

## Pending before Google Play (v1)
1. Decide the **package ID** now (`com.fastflow.transfer` vs a BeamLocal id) because it is permanent after the first upload. Changing it means moving the Kotlin package folders and updating manifest/gradle/channels: risky; keeping it is fine (users only see it in the Play URL).
2. **Google account** for Play Console (the user's attempt to create a new Gmail failed on SMS verification; developer account fee + identity verification).
3. Store listing: description (EN/AR/FR), 512x512 icon, 1024x500 feature graphic, phone screenshots; privacy URL above.
4. Play Console forms: Data safety (no data collected by the developer; mention play-services-location only if asked), content rating, ads = none, target audience, permissions declarations (`READ_MEDIA_*`, Bluetooth/Nearby, location, foreground service `dataSync`, camera).
5. Closed testing: personal accounts created after 2023-11-13 needed 12 testers for 14 days (from earlier research; **re-check the current rule** in the Play Console).
6. Optional: test Settings > Notifications switches (never tested).

## v2 plan (agreed order)
1. **QR local web** (Android as a tiny HTTP server): iPhone/PC scan a QR or type a short URL and download files (Android -> any device) or upload from a web page (any device -> Android). Plain HTTP on the LAN with a long random token, closes after the transfer, the phone asks the user to allow the device; warn about public Wi-Fi. No backend, no HTTPS (self-signed shows warnings). Same Wi-Fi or phone hotspot needed. iOS app is out of scope.
2. **History grouping**: one history row per send ("1000 photos, 2.3 GB") instead of one per file (store keeps only 30 rows; a big send pushes older ones out).
3. **Resume + engine in the foreground service** (together): file-level resume after reconnect; transfer survives swiping from recents; MIUI may still kill it. Hardest item.
4. **Speed**: pipeline the receiver ack / start the next file before the previous ack, and hash the next file early (the prefetch attempt was reverted, find out why first). Real limiter is the Wi-Fi band (Redmi 8A is probably 2.4 GHz only).
5. **In-app install of split apps** on the receiver (PackageInstaller + REQUEST_INSTALL_PACKAGES declaration, risk with Play, and the CPU/density/language splits are device-specific: arm64 splits may fail on the 32-bit Redmi).

## Ideas
- Show an in-app tip when Bluetooth is used instead of Wi-Fi; write straight into MediaStore (one fewer copy); Arabic/French web pages exist for AR only (French opens English).

## To resume in a new chat (another Claude account)
Upload: this file, `HANDOFF.md`, a zip of `lib`, `test`, `pubspec.yaml`, a zip of the `android\app` files (manifest, `build.gradle.kts`, the Kotlin folder), `git log --oneline -15`, `git status --short`. Tell the new Claude to read the "How to work with the user" section first, then ask the user which pending item to do (default: finish the checks in "Open issues", then the Play Console steps).
