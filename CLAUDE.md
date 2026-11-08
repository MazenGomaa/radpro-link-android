# UT334A companion app (Flutter, Android): start here

Goal (user, 2026-11-04): a Flutter Android app that controls the UNI-T UT334A running Rad Pro over USB OTG,
logs its data, and shows it later. Nothing is decided yet beyond that: plan with the user first. The parent
`../CLAUDE.md` (hard rules, working style) applies here too.

## Rules (user, 2026-11-04)
1. **Never assume, always ask.** Anything unclear or undecided: ask the user before acting.
2. **Plan first.** Write a plan and get the user's OK before any code or setup change.
3. **Keep this file small.** Move details into `docs/` (in this folder) and link them from here.
4. **Tests go through a debug APK.** No phone is connected to the PC, so `flutter run`/adb is not possible.
   Every test build is a debug APK sent to the user, and the app must have an in-app debug log window with a
   **Copy** button so the user can paste the log back here.
5. **All work stays inside `android-app/`**, including every .md file. Files outside may be read for reference
   (protocol, firmware) but never written.

## Plan and log
- Current plan: `docs/plans/2026-11-08-multi-device-settings-picker.md` (spec: `2026-11-05-devices-bluetooth-settings.md`).
- Done plan: `docs/plans/2026-11-04-rad-pro-link.md` (Rad Pro Link, `com.mazengomaa.radprolink`, 1.0.0+11).
- App decisions and APK test results: `docs/notes.md` (dated).

## Next session (start here)
Task plan `docs/plans/2026-11-08-multi-device-settings-picker.md` is **written and approved (ranges confirmed
2026-11-08), not started**. Scope: Settings (APK +12) then Picker/profiles (+13); Bluetooth (+14) is later.
First ask the user: Native or Subagent-driven execution (Native recommended). Then run the plan task by task,
stop after each APK for the user's log. Parent spec: `docs/plans/2026-11-05-devices-bluetooth-settings.md`.
No hardcoded values; must work on other phones. Previous plan: all 6 tasks done, +11 passed (125 tests). Unanswered offers: replace the unit UID published in a
test/notes; push ea91926+ to the public repo. Public repo: github.com/MazenGomaa/radpro-link-android
(app-only history via `git subtree split --prefix=android-app`). Open firmware items (fork, need "erase it"):
whole-hour zones only; `stopDatalogRead()` on unplug (review #6). Next APK = +12 (Settings).

Hard-won facts (details in `docs/notes.md`):
- Test phone: Samsung test phone (arm64). Send only `app-arm64-v8a-release.apk`.
- APKs are **release, split per ABI** (debug is 144 MB, upload limit 30 MiB): `docs/dev.md`.
- CH340 quirk: a reply whose length is a multiple of 32 bytes (GET deviceId = 64) is held by Android until the
  next short reply. `RadProClient` sends a "kick" (`GET devicePower`) after 500 ms of silence. Do not remove it.
- `usb_serial` is a patched local copy in `third_party/usb_serial` (AGP 9 needs it).
- Tool quirks: in Bash heredocs, backslash escapes (carriage return / line feed) get mangled: write Dart with byte
  values `[13, 10]` or use the Write tool; with CRLF files normalise line endings before matching in python.
- The skill scripts (`task-start`, `task-done`) write outside `android-app/`: not used (rule 5).
- `docs/progress-ledger.md` replaces them: append one line per task there.

## Build & test
Commands, APK procedure and version-bump rule: `docs/dev.md`.
Plan execution ledger (what is done): `docs/progress-ledger.md`.

## Where to find things
| Need | Where |
|---|---|
| Serial protocol (commands, replies, datalog format) | `../radpro/docs/comm.md` |
| What the firmware actually accepts (source of truth) | `../radpro/platform.io/src/peripherals/comm.c` (`getTable`, `setTable`) |
| UT334A build flags (which features are compiled in) | `../radpro/platform.io/platformio.ini`, section `[uni-t-ut334a]` |
| Rad Pro user/reference manuals | `../radpro/docs/users-manual.md`, `../radpro/docs/reference-manual.md` |
| USB serial hardware inside the unit (CH340G, wiring) | `../docs/ut334a-hardware.md` آ§7 |
| Project log, OTG test result, 50 Hz hum usage rule | `../docs/ut334a-notes.md` (latest entries at the end) |
| Port code (FM33 platform layer) | `../radpro/platform.io/src/fm33/` |

## Known facts (verified)
- Link: phone USB-C to unit USB-C, plain C-to-C cable. Phone powers VBUS (unit has 5.1 kخ© CC). CH340G
  USB serial, 115200 8N1, no flow control. Tested 2026-11-04 with "Serial USB Terminal" (Kai Morich):
  detection, `GET deviceId` â†’ `OK UNI-T UT334A;Rad Pro 3.1.2test2/en`, reads and replug all worked.
- Requests and replies end in `\r\n`; replies start with `OK` or `ERROR`.
- UART opens only while USB power is present; unplugging closes it.
- GET (from `comm.c`): deviceId, devicePower, deviceBatteryVoltage, deviceTime, deviceTimeZone, tubeType,
  tubeTime, tubePulseCount, tubeRate, tubeDeadTime, tubeSensitivity, tubeDeadTimeCompensation, datalog,
  randomData (some entries are build-flag dependent: check `comm.c`).
- SET: devicePower, deviceTime, deviceTimeZone, tubeTime, tubePulseCount. The UT334A build has no
  `TUBE_HV_PWM`, so the HV frequency/duty commands are **not** available.
- Menu settings (alarms, units, averaging, logging interval, display, sound) are **not** on the serial
  interface. Controlling them would need new firmware commands in the fork: a separate firmware task, decide
  with the user; flashing follows the parent hard rules ("erase it" only).
- Usage rule: do not hold the unit while it is plugged into a PC whose charger is connected (false counts).
  A phone on battery is fine.

## Notes
- Never read from, copy or publish `../backup/` or `../analysis/`.
