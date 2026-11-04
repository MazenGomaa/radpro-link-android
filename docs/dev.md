# Build & test (Rad Pro Link)

Run from `android-app/`.

| What | Command |
|---|---|
| All tests | `flutter test` |
| One test | `flutter test test/protocol/line_framer_test.dart --plain-name "drops noise lines"` |
| Static analysis | `flutter analyze` |
| Debug APK | `flutter build apk --debug` |
| APK path | `build/app/outputs/flutter-apk/app-debug.apk` |

## APK procedure
1. Bump the build number in `pubspec.yaml` (`version: 1.0.0+N`) for every APK.
2. Build the debug APK (command above).
3. Send it to the user with SendUserFile, with the test checklist from the plan.
4. Stop and wait for the user's report and the pasted debug log (debug log screen > Copy).
5. Log the result in `docs/notes.md` (dated).

No phone is connected to the PC: no `flutter run`, no adb.
Progress ledger for plan execution: `docs/progress-ledger.md`.

## APK size (decided 2026-11-04)
The debug APK is ~144 MB; SendUserFile limit is 30 MiB. Test APKs are therefore **release, split per ABI**
(debug-signed, same in-app debug log): `flutter build apk --release --split-per-abi`, then send
`build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (+ `app-armeabi-v7a-release.apk` for old 32-bit phones).
Approach taken from RFwalker (`Fapps/RFwalker/docs/progress/HANDOFF.md`). SendUserFile is deferred: load it with
ToolSearch `select:SendUserFile`.
