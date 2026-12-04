# UT334A companion app (Flutter, Android): start here

Goal (user, 2026-11-04): a Flutter Android app that controls the UNI-T UT334A running Rad Pro over USB OTG,
logs its data, and shows it later. Own repo since 2026-12-04 (split out of the firmware project, which ports
Rad Pro to the UT334A). This repo is self-contained: everything the app needs is under `docs/`.

## Rules (user, 2026-11-04)
1. **Never assume, always ask.** Anything unclear or undecided: ask the user before acting.
2. **Plan first.** Write a plan and get the user's OK before any code or setup change.
3. **Keep this file small.** Move details into `docs/` and link them from here.
4. **Tests go through a debug APK.** No phone is connected to the PC, so `flutter run`/adb is not possible.
   Every test build is an APK sent to the user, and the app must have an in-app debug log window with a
   **Copy** button so the user can paste the log back here.
5. **All work stays inside this repo**, including every .md file. Other projects may be read for reference
   (firmware, protocol) but never written.

## Rules carried over from the firmware project
- Never flash, erase or write the unit's flash or option bytes unless the user says **"erase it"** in the current
  conversation. Firmware changes (new serial commands etc.) are done in the firmware project, not here.
- Never read, copy or publish the firmware project's private `backup/` or `analysis/` folders.
- Never assume a pin or value that is not documented or measured by the user: write "unknown".
- Short plan before each step, then do it; stop for confirmation at the end of each step. For live tests the
  user wants one state at a time, held until they report.
- Privacy: no personal email (commits use the GitHub noreply address), no phone model, no unit UID in anything
  pushed.

## Plan and log
- Current plan: `docs/plans/2026-11-08-multi-device-settings-picker.md` (spec: `2026-11-05-devices-bluetooth-settings.md`), Tasks 1-9 done.
- Done plan: `docs/plans/2026-11-04-rad-pro-link.md` (Rad Pro Link, `com.mazengomaa.radprolink`, 1.0.0+11).
- App decisions and APK test results: `docs/notes.md` (dated).

## Next session (start here)
Plan `docs/plans/2026-11-08-multi-device-settings-picker.md` (Native execution, on main): **Tasks 1-9 done**,
Settings accepted (+12 log, +13 "all fine"). **APK 1.0.0+15 sent 2026-11-09, user tests it next session:**
1. Picker (tap the status top right) lists `1A86:7523`; tap it -> "Remembered" + Forget; hint line under the list
   ("Tap a device to remember it and connect."); log shows `PICK remembered 1A86:7523 ...`.
2. Unplug/replug -> reconnects to the same unit (`USB event -> connect`). 3. Forget (`PICK forgot`), pick again.
4. Bluetooth segment shows "coming in the next version", back to USB. 5. Hub/other USB device: link stays.
6. Optional: looped FTDI listed, opens, requests time out cleanly. 7. Settings > Device profiles: edit, Reset to preset.
After the log: notes entry, then Task 10 is mostly done (README/CLAUDE updated 2026-11-09; check), then the final
whole-branch review (self-review unless the user asks for a subagent), rulings list to the user. Then Part 3 Bluetooth.
Ledger: `docs/progress-ledger.md` (all rulings). +14 log: picker never used (no Forget seen) -> hint + PICK logs in +15.
Open: the real unit UID is in `docs/notes.md` (2026-11-04 entry) and in git history; ask the user whether to
replace it (history rewrite) before the repo goes public. Open firmware items (firmware project, need "erase it"):
whole-hour zones only; `stopDatalogRead()` on unplug.
Next APK = +16.

Hard-won facts (details in `docs/notes.md`):
- Test phone: arm64. Send only `app-arm64-v8a-release.apk`.
- APKs are **release, split per ABI** (debug is 144 MB, upload limit 30 MiB): `docs/dev.md`.
- CH340 quirk: a reply whose length is a multiple of 32 bytes (GET deviceId = 64) is held by Android until the
  next short reply. `RadProClient` sends a "kick" (`GET devicePower`) after 500 ms of silence. Do not remove it.
- `usb_serial` is a patched local copy in `third_party/usb_serial` (AGP 9 needs it).
- Tool quirks: in Bash heredocs, backslash escapes (carriage return / line feed) get mangled: write Dart with byte
  values `[13, 10]` or use the Write tool; with CRLF files normalise line endings before matching in python.
- The superpowers skill scripts (`task-start`, `task-done`) are not used; `docs/progress-ledger.md` replaces them:
  append one line per task there.

## Repo
- GitHub: github.com/MazenGomaa/radpro-link-android (`origin`, private). History rewritten 2026-12-04 (noreply
  author, phone model removed); the repo was deleted and recreated so no old commit survives on GitHub.
  Ask before any push.

## Build & test
Commands, APK procedure and version-bump rule: `docs/dev.md`.
Plan execution ledger (what is done): `docs/progress-ledger.md`.

## Where to find things
| Need | Where |
|---|---|
| Serial protocol (commands, replies, datalog format) | `docs/reference/radpro-comm.md` (copy of Rad Pro `comm.md`, MIT) |
| What the UT334A firmware accepts, build flags | `docs/reference/firmware-commands.md` |
| USB serial hardware inside the unit, OTG test, 50 Hz hum usage rule | `docs/reference/ut334a-usb-serial.md` |
| Firmware source (if a fact is missing above) | github.com/MazenGomaa/radpro-ut334a, branch `ut334a` (`platform.io/src/peripherals/comm.c`) |

## Known facts (verified)
- Link: phone USB-C to unit USB-C, plain C-to-C cable. Phone powers VBUS (unit has 5.1 kOhm CC). CH340G
  USB serial, 115200 8N1, no flow control. Tested 2026-11-04 with "Serial USB Terminal" (Kai Morich):
  detection, `GET deviceId` -> `OK UNI-T UT334A;Rad Pro 3.1.2test2/en`, reads and replug all worked.
- Requests and replies end in `\r\n`; replies start with `OK` or `ERROR`.
- UART opens only while USB power is present; unplugging closes it.
- GET/SET lists and missing HV commands: `docs/reference/firmware-commands.md`.
- Menu settings (alarms, units, averaging, logging interval, display, sound) are **not** on the serial
  interface. Controlling them would need new firmware commands: a firmware-project task, decide with the user.
- Usage rule: do not hold the unit while it is plugged into a PC whose charger is connected (false counts).
  A phone on battery is fine.
