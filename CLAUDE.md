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
- Current plan: `docs/plans/2026-11-04-rad-pro-link.md` (Rad Pro Link, `com.mazengomaa.radprolink`).
- App decisions and APK test results: `docs/notes.md` (dated).

## Next session (start here)
Build the plan from Task 1. Not started yet, no code exists. Before any code, ask the user two open questions:
1. Execution: **Native** (build here, one whole-branch review at the end; recommended in the plan handoff) or
   **Subagent-driven** (fresh agent + reviewer per task)?
2. Commits: commit after each task? (`android-app/` is still untracked in the private repo.)
Then follow the plan's steps; at each APK step send the APK and stop until the user reports.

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
| USB serial hardware inside the unit (CH340G, wiring) | `../docs/ut334a-hardware.md` §7 |
| Project log, OTG test result, 50 Hz hum usage rule | `../docs/ut334a-notes.md` (latest entries at the end) |
| Port code (FM33 platform layer) | `../radpro/platform.io/src/fm33/` |

## Known facts (verified)
- Link: phone USB-C to unit USB-C, plain C-to-C cable. Phone powers VBUS (unit has 5.1 kΩ CC). CH340G
  USB serial, 115200 8N1, no flow control. Tested 2026-11-04 with "Serial USB Terminal" (Kai Morich):
  detection, `GET deviceId` → `OK UNI-T UT334A;Rad Pro 3.1.2test2/en`, reads and replug all worked.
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
