# Rad Pro Link: decisions and test log

## 2026-11-04: rules and plan
- Rules (user): never assume, always ask; plan first; keep CLAUDE.md small, details in `docs/`; tests only via
  debug APKs with an in-app debug log + Copy (no phone on the PC); all work inside `android-app/`.
- Decisions (user): all four features in one plan (live, phone logging, history + CSV export, unit datalog import);
  `usb_serial`; poll every 1 s; logging continues with screen off (foreground service); SQLite; dose unit
  chosen per log session (cpm only / µSv/h / µGy/h); history = chart + stats + table; controls = time/zone sync,
  power, erase unit datalog, tube time/pulse count; name "Rad Pro Link", `com.mazengomaa.radprolink`;
  APKs sent to the phone via the session file sender.
- Plan written: `docs/plans/2026-11-04-rad-pro-link.md` (6 tasks, 4 test APKs). Not started.
- Build deferred to a new session (user). Open: execution method (Native recommended / Subagent-driven) and
  whether to commit after each task: ask at the start of that session.

## 2026-11-04: APK 1 (1.0.0+1) sent
- Plan Tasks 1-2 done (20 unit tests green). usb_serial 0.5.2 needed a patched Gradle file for AGP 9.1 (`third_party/usb_serial`).
- Debug APK 144 MB > 30 MiB upload limit; sent release split-per-ABI APKs (arm64 15 MB, v7a 13 MB) as the user suggested (RFwalker approach).
- Waiting for the user's test report + pasted debug log (checklist: install; plug unit; allow USB permission; values update each second; unplug -> disconnected; replug -> reconnects; debug log > Copy).
- Test phone: a test phone (arm64-v8a) -> send only the arm64 APK from now on.

## 2026-11-04: APK 1 result and 1.0.0+2
- APK 1 (+1) on the test phone: connected, USB permission OK, CH340 vid=0x1a86 pid=0x7523 "USB Serial", live values every second (tubeRate, pulses, battery 4.18 V, time), disconnect on unplug. Passed.
- Bug found in the log: the first request (`GET deviceId`) got its reply 3.0 s late, 11 ms after the 3 s timeout. Replies carry no request id, so the stale reply was matched to the next request and the initial reads were shifted by one (sensitivity/type/power got wrong values, "Bad decimal"/"Bad uint32"). Why the first reply took >3 s: unknown (unit or Android USB layer).
- Fix in +2: after a timeout the client holds the next request for 1 s and drops lines arriving meanwhile (log tag RX-LATE); a timed-out initial read is retried once. Tests added for both. Also: debug log screen has a Save button (file picker, `radprolink-log-YYYYMMDD-HHMMSS.txt`), user request.
- The unit's reply to `GET tubeType` was `UT334A` in the shifted data only as a mapping guess; verify real values in the +2 log (sensitivity looked like 68.270, tube type, power, timezone 0.0).

## 2026-11-04: +2 result, 1.0.0+3
- +2 on the test phone: Save-log button works (file saved, log received). Live polling clean (about 6 ms per reply, pulses/battery/time correct, unplug -> disconnected).
- Still wrong: connect-time reads. `GET deviceId` (sent first, twice with the retry) got no complete reply within 3 s; both replies appeared only right after the *next* write (7 ms after TX tubeSensitivity, and again with TX tubeType), then everything after was shifted by one, plus a stray `ERROR` after connect. The same pattern happened in the +1 log (reply 11 ms after the next TX). Screen showed Tube = the device id string, Sensitivity `--`.
- Real values recovered from the shifted replies: tubeSensitivity 68.270, tubeType UT334A, deviceTimeZone 0.0 (devicePower unknown); the id reply is `OK UNI-T UT334A;Rad Pro 3.1.2test2/en;0123456789abcdef01234567`.
- Firmware facts (read-only): `GET deviceId` is the only two-part reply (comm.c `TRANSMIT_DEVICEID`: part 1 `OK <id>;` is sent from the UART IRQ, state becomes COMM_TX_READY, part 2 UID + CRLF is appended by the main loop in `updateComm`); in COMM_TX_READY the IRQ in `fm33_comm.c` ignores received bytes. The main loop runs every SysTick (`syncTick`), so a multi-second delay is NOT explained by reading the code. Cause unknown: unit-side or phone/USB-side.
- +3: reads sensitivity/type/power/tz first, `GET deviceId` LAST and never retried (a stall can no longer shift the other values); debug log now has `RX-PART` lines (every chunk that does not end a line, and every chunk continuing one) to show when the first half of the id reply arrives. Open: if the second half only arrives after the next write, that is a firmware bug to fix in the fork (needs "erase it" to flash, a separate task).

## 2026-11-04: +3 result, root cause found, 1.0.0+4
- +3 on the test phone: sensitivity 68.27, tube UT334A, power 1, tz 0.0 all correct on screen; dose rate 0.193 µSv/h shown. `GET deviceId` still got nothing for 3 s, then the full id line arrived 5 ms after the first poll's TX, in the same chunk as the poll's own reply (`OK 12.346`). No `RX-PART` lines: the id line arrived whole, not in halves.
- **Root cause (hypothesis that fits all three logs, not yet confirmed on the bench): CH340 quirk.** The id reply is exactly 64 bytes (`OK ` + 12 + `;` + 21 + `;` + 24 hex + CRLF) = two full 32-byte USB packets; the CH340 sends no zero-length packet, so Android's read keeps waiting for a short packet and delivers the reply only together with the next short reply. This is NOT a firmware bug and not a timing bug in the app. It affects any reply whose length is a multiple of 32 bytes (also the end of about 1 in 32 datalog downloads).
- Fix in +4 (`RadProClient`): after 500 ms of silence while a request is in flight, send a "kick" (`GET devicePower`, short reply) to flush the stuck bytes. Lines then arrive as [real reply, kick reply]: first completes the request, second is dropped (`RX-KICK` log lines). A lone line `OK 0`/`OK 1` is the kick reply only, so the request fails (original lost); any other lone line is taken as the real, slow reply. Tests use a fake transport that reproduces the quirk (`holdFullPackets`).
- Check in the +4 log: a `KICK` line about 0.5 s after `TX GET deviceId`, then `RX-KICK flushed 2 lines`, and the unit id on screen.

## 2026-11-04: APK 1 accepted (1.0.0+4)
- Log 21:16: `KICK` 0.5 s after `TX GET deviceId`, `RX-KICK flushed 2 lines`, id shown on screen (`UNI-T UT334A · Rad Pro 3.1.2test2/en · 0123456789abcdef01234567`), no poll failures. The CH340 full-packet explanation is now confirmed by the fix working.
- Task 2 done. Save-log gave `Saved: /document/1814` (content URI, works). Next: Task 3 (SQLite, background logging).

## 2026-11-04: APK 2 (1.0.0+5) sent
- Task 3 done: SQLite store (sessions/readings), LogRecorder, Android foreground service (type connectedDevice, notification "Rad Pro Link: logging, N readings"), Start/Stop log with unit picker on the Live screen. App start closes dangling sessions (debug log shows how many).
- Test checklist for the user: install over +4; plug unit; allow the notification permission when asked; Start log, pick µGy/h; check the notification; screen OFF for 10 minutes; screen on: reading count about +600; unplug and replug during logging: same session continues; Stop log; save the debug log.
- Open risk: Samsung battery optimisation may kill the service; the log will show it (`FGS` lines, gaps in readings).

## 2026-11-04: APK 3 (1.0.0+6) built: Tasks 4-6 together
- User asked to do the next tasks first and test afterwards, so Tasks 4, 5, 6 were built back to back (80 unit tests, analyze clean) and one APK covers them plus the still-open APK 2 checks.
- Task 4: bottom nav Live / History / Controls; History list (swipe to delete, confirm); Session screen with Chart (pinch zoom/pan, right axis = dose rate), Stats, Table; CSV export via share sheet (UTC ISO time, `.` decimals). Live screen shows the dose rate in the recording session's unit (hidden for cpm-only).
- Task 5: History > "Download from unit" (asks the dose unit for the imported sessions), progress in bytes, Cancel (discards the reply once the unit finishes sending). Re-download adds only new records; a unit session that grew is appended to.
- Task 6: Controls tab: device card (id, UID, tube, sensitivity, power, unit zone, unit clock, clock minus phone), Sync time & zone, Power switch, Set tube time / pulse count, Erase unit datalog (confirm).
- Firmware fact (read-only, `rtc.c` `setDeviceTimeZone`): the unit stores **whole-hour zones only** (`(int)(value + 12) - 12`); a phone offset like +5:30 becomes +5 (−3:30 becomes −4). The app warns before syncing in that case.
- Test checklist (one step at a time, user reports each):
  1. Install over +5, plug unit: connects, id on screen, three tabs.
  2. (APK 2 checks) Live > Start log, pick µGy/h: notification shown, dose rate shown in µGy/h.
  3. Screen off 10 min, screen on: reading count about +600.
  4. Unplug and replug while logging: same session continues. Stop log.
  5. History: the session is listed; open it: Chart (pinch/drag), Stats, Table look right.
  6. Export CSV (share icon) to Files/Drive and open it.
  7. History > Download from unit: sessions appear (device icon); download again: "0 record(s) added".
  8. Controls: card values; Sync time & zone: clock minus phone about 0 s.
  9. Power switch off, then on. Set tube time to its current value (pre-filled).
  10. Erase unit datalog only if the user wants it. Then debug log > Save/Copy.

## 2026-11-05: APK 3 (+6) first report (log 04:25, CSV of session 23, 3 screenshots)
- Works: connect + kick, History list, Session screen, CSV export, Power off/on, Sync (unit answered OK).
- Chart left axis crowded: fl_chart prints a label at maxY (peak*1.1, e.g. "24.2" over "24", "1.64 K" wrapped
  in 44 px). Bottom axis labels hidden under the Android nav bar (Session screen body not in a SafeArea).
- Sync then "Unit clock - phone" = -1 s every time. Unit clock is whole seconds; the app compares it with the phone's
  ms time truncated. SET at phone .497 s -> unit runs up to 1 s behind. Whether the FM33 RTC resets its sub-second
  phase on a BCD write is unknown (`fm33_rtc.c` only writes the BCD fields).
- Before the sync the unit clock was +7246 s ahead (2 h 0 min 46 s: local time stored as UTC earlier + drift), so all
  unit sessions logged before 2026-11-05 04:24 show 2 h late.
- First download failed: `Bad datalog record 1767290919,9063556532,9072` (bytes lost in the middle of the stream,
  before the kick; the second download of the same data was clean: `1767290919,9067;1790878129,...`). Where the bytes
  were lost (unit, CH340, phone) is unknown. Transfer rate about 6.6 KB/s, 29.7 KB in 4.4 s.
- Clock step bug: the sync moved the unit clock back 2 h inside an open unit session. The unit then logged records at
  1793845486.. into the same session; the import sorted them into the middle by time -> 1490 cpm spike (1167 pulses in
  47 s) and a pulse-count "reset". Dedupe by device time alone also dropped a new record whose time equalled an old one
  (1793845499).
- "Weird dates": unit sessions with years 2002-2005, 2025-01-01 00:00 and 2088-2102 = records written while the unit
  clock was not set or corrupt (e.g. 4189775056 = 2102). Only times before 2020 are flagged clock_suspect, so the
  future ones are not. Many have 1-2 records (0 s), too few for a chart.
- User decisions: wrong-date sessions are kept and marked (not skipped); "download did not work" = the error after
  picking µSv/h (the garbled reply above).

## 2026-11-05: +7 passed; 1.0.0+8 = design pass
- +7 (fixes above, commit `7682c52`): user reports the test steps pass.
- Design review (frontend-design skill) accepted in full by the user. +8:
  - Look: graphite background, steel-blue actions, radiation-sign yellow only for "attention" (logging, wrong
    clock). Font Barlow Semi Condensed (SIL OFL, bundled in `assets/fonts`, about 320 KB, tabular digits). `lib/ui/theme.dart`.
  - App bar: connection badge (dot / spinner / hollow dot) instead of "State: connected" on Live.
  - Live: dose rate is the big number (log unit, µSv/h when not logging; cpm if cpm-only or no sensitivity), cpm
    below; Pulses / Battery (2 decimals) / Unit clock (local HH:mm:ss); Start/Stop log is the main button, logging
    line with yellow dot, elapsed time and count; Connect/Disconnect is a text button; hint text when unplugged.
  - History: Download is a floating button; day headings (Today / Yesterday / date); wrong-clock sessions in an
    "Unknown date" section at the end; rows say Unit log / Phone log, duration, records, average dose rate
    (`AppDatabase.sessionSummaries`, SQL window functions, same rules as `computeStats`, tested).
  - Session: title day + time and source; Average / Maximum / Total dose above the chart; axis unit labels; zoom
    hint once per app run.
  - Controls: plain-language results ("Unit clock set to phone time", "The unit refused ..."), power subtitle,
    tube time shown in hours while typing, labels without "...".

## 2026-11-05: +8 result, 1.0.0+9
- +8 on the test phone (log 05:01): everything works as described. Downloads 3.6-4.7 s, 30.6 kB, re-download adds 0.
- Bug in the log (05:01:09): download timed out. The only kick went out 0.5 s in, while the unit was still sending
  (ignored); the last part was then held by the CH340 for 3 s (full-packet quirk at the end of the stream) and came
  out only with the next poll ("Bad decimal" on that poll). Fix in +9: another kick after every 0.5 s of silence,
  but only if bytes arrived since the previous kick (a silent unit still gets one). Real reply = first line that is
  not `OK 0`/`OK 1`. Tests reproduce the log.
- User note: pop-up messages covered buttons at the bottom. User chose: floating, 3 s, swipe down to dismiss,
  bottom room on every screen; the Download button is now the shell's FAB so messages float above it.
- The user did not re-download the old unit logs: session 23 is still the merged one (1261 readings).

## 2026-11-05: report at 08:22 was from the old app; 1.0.0+10
- Log 08:22 and screenshots show the pre-+9 app (log text kick reply dropped, no (kick N); full-width snackbar).
  The +9 APK on the PC has the new strings. The 08:21:47 timeout is the same single-kick bug +9 fixes.
  Asked the user to reinstall +9; +10 shows the version on Controls and in the first log line to tell builds apart.
- User requests: Connect/Disconnect did not look like a button -> outlined full-width button with a USB icon
  (user's choice). Swipe left/right to change tabs -> PageView in HomeShell (pages kept alive); History delete
  moved from swipe to long-press + confirm (user's choice), with a hint line at the end of the list.

## 2026-11-05: +10 passed (log 08:35)
- User: "All good". Log starts with APP started, version 1.0.0+10.
- Download 08:35:13: kicks 1-3 went out while the unit was still sending (ignored, as expected), reply complete in
  4.1 s (34.3 kB), 1 new session / 18 records, 2014 already stored. No timeout: the repeated-kick fix works on the unit.
- Sync pressed 3 times; one landed between poll commands and was queued in order (no clash).
- One short connect -> disconnect -> connect at start (08:34:19, 1 s); recovered on its own. Cause unknown (not seen before).

## 2026-11-05: APK 2 checklist closed
- User: screen off 10 min while logging and unplug/replug during logging: "Both are fine".

## 2026-11-05: icon, whole-app review, 1.0.0+11
- Icon: radiation trefoil (#F2C230) on graphite (#1E2428); adaptive vector + monochrome (Android 13 themed) +
  legacy PNGs, drawn from the ISO 361 proportions (disc R, blades 1.5R..5R, 60 deg).
- Fresh reviewer agent over the whole app (branch review/whole-app): 7 Important, 11 Minor, all checked against
  the code and fixed with tests (107 -> 125 tests):
  1. GET deviceId failed at connect -> UID null -> a download stored every record again. Now re-read before the
     download; still unknown -> refused (UnitIdUnknown), nothing written.
  2. Unit log ring wrap cut a running session's `;;` and first records -> it became a new History entry. Now a
     downloaded part continues the stored session holding its first known record (record -> session map).
  3. Forward clock step inside a unit session (sync after an RTC reset) was not split. Now split on a jump
     > max(1 h, 10x median interval) as well as on a step back.
  4. Rates used the unit clock when it moved (0/2 s poll jitter -> phone averages ~33% low; syncs added steps).
     Now t_ms only (phone time for phone logs; unit logs store unit time in t_ms anyway). Old phone readings keep
     their stored rate_cpm.
  5. Set tube time pre-filled 0 when GET tubeTime failed. Now no dialog without a fresh read (same for pulse count, #11).
  6. Firmware (not fixed, outside the app): unplug mid-download leaves `datalog.read.active` set, so the unit stops
     logging and answers ERROR to GET datalog until power off/on, SET deviceTime or erase. Suggested fork fix:
     `stopDatalogRead()` in `clearComm`/`closeComm` (flash only after "erase it"). App: "turn the unit off and on".
  7. 3 failed polls -> disconnected for good, log silently stopped. Now reconnect after 2/5/10/30 s (stops on user
     Disconnect or unplug); the notification says "unit not connected" after 5 s without readings.
  8-18: sync holds polls and waits for an idle link; "zone refused" message; cached unit state cleared on
     disconnect and devicePower polled; connect generation counter; USB detach filtered to the CH340; delete
     blocked during a download (and appends to a deleted session dropped); History reload sequence; 200 ms settle
     after kicked replies; SQLite < 3.25 fallback for summaries; dialog controller disposed.
- Not fixed (test gaps only): LogRecorder.stop() during start(); swiping the app away while logging (plugin
  behaviour unknown).

## 2026-11-05: +11 passed (logs 10:01, 10:02)
- Icon OK (user). Download: 35764 chars, 4 kicks, 4.2 s, "0 added, 2117 already stored" (no duplicates).
- Set tube time / pulse count dialogs: fresh GET tubeTime (117989 s) and GET tubePulseCount (28654) right before
  opening, values shown correctly (user); Cancel sent no SET.

## 2026-11-05: next feature plan approved (devices, Bluetooth, settings)
- Plan: `docs/plans/2026-11-05-devices-bluetooth-settings.md` (approved; build starts in a new session).
- User decisions: picker = USB or Bluetooth first (persisted), then the available devices of that type;
  facts stay in code but the app must work on other phones; test with a looped FTDI and a looped HC-05
  (or either on the PC); order Settings -> Picker -> Bluetooth, one APK each; `shared_preferences` OK.
- Found: other Rad Pro devices (GMC-800 v2, GC-01/03, FS-600/1000/5000) use the MCU's USB CDC 0483:5740
  (`radpro/platform.io/src/stm32/stm32_comm.c`); GMC-800 v1 a CH340; FS2011 an add-on adapter. Same protocol.
  Only the app's CH340-only filter (serial_transport.dart, main.dart, device_filter.xml) blocks them.
- A looped adapter echoes the request, which the framer drops: it tests open/detect/IO/link loss, not a session.

## 2026-11-08: task-by-task plan written (Parts 1 and 2)
- Plan: `docs/plans/2026-11-08-multi-device-settings-picker.md` (10 tasks: Settings -> APK +12, Picker/profiles -> APK +13).
- User chose scope "Parts 1 and 2 in order" (Bluetooth = Part 3, later) and confirmed the settings ranges table.
- Execution method not chosen yet (Native recommended). No app code written this session.

## 2026-11-09: APK 1.0.0+12 (Settings) tested by the user: works
- Log: connect at 1 s polls, poll interval changed to 2000 ms, reconnect at 09:56:10 -> polls 2 s apart
  (12.898, 14.899, 16.899 ...). CH340 kick still flushes GET deviceId. UT334A connects and reads normally.
- User feedback on the screen: does not look like a settings menu; expanding a section pushes the lower
  sections out of reach; wants an explicit Save/Apply so edits are visibly confirmed. Redesign planned with the user.

## 2026-11-09: APK 1.0.0+13 (redesigned Settings) tested by the user: all fine
- Sub-pages per group, edit dialog with Save/Cancel, "Saved. Applies on the next connect". Part 1 done.

## 2026-11-09: ERROR means absent (plan Task 6)
- An ERROR reply to a GET at connect (tubeType, tubeSensitivity, deviceTimeZone, ...) marks the field unsupported: hidden in
  the UI, logged as INFO, not retried, link not failed. The five polling GETs (tubeRate, tubePulseCount, deviceBatteryVoltage,
  deviceTime, devicePower) stay required: a device without them is out of scope (3 failed polls -> reconnect as before).

## 2026-11-09: APK 1.0.0+14 (picker, profiles) first log
- Connects at start (nothing remembered -> first device), opened `1A86:7523 115200 8N1 kick=on` (CH340 preset), kick
  flushes deviceId, polls 1 s, time sync OK, 3 datalog downloads (267 added, then 0 new). User found no Forget button:
  the picker was never used to tap a device (Forget shows only on the remembered one); the UI did not say so.
- +15: hint "Tap a device to remember it and connect." under the list; `PICK remembered/forgot` debug lines.
  User tests +15 in the next session (checklist in CLAUDE.md).

## 2026-12-04: own repo, privacy rewrite, folder move
- Split out of the firmware project (`git subtree split`), folder moved to `Desktop/Projects/radpro-link`.
- Privacy (user): history rewritten with git-filter-repo (author email -> GitHub noreply, phone model -> "test
  phone"), docs changed to "a test phone". GitHub repo radpro-link-android deleted by the user and recreated
  (private), clean `main` pushed. Backup of the pre-rewrite folder kept outside the project folder.
- Self-contained: Rad Pro `comm.md` (MIT), the firmware GET/SET tables and build flags, and the USB serial / hum
  notes copied into `docs/reference/`; CLAUDE.md and plans no longer point into other projects.
- `pubspec.lock` committed (the parent repo ignored `*.lock`; apps should commit it). Clean build after the move.
- Unit UID (user, same day): replaced in docs, tests and history by the placeholder `0123456789abcdef01234567`
  (second rewrite, force-pushed). Backup moved to `I:\claude-backup\radpro-link-backup-2026-12-04`.
- Repo made public again (user).
