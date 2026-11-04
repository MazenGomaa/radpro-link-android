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
