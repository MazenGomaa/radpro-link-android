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
- Test phone: Samsung Galaxy test phone (arm64-v8a) -> send only the arm64 APK from now on.

## 2026-11-04: APK 1 result and 1.0.0+2
- APK 1 (+1) on the test phone: connected, USB permission OK, CH340 vid=0x1a86 pid=0x7523 "USB Serial", live values every second (tubeRate, pulses, battery 4.18 V, time), disconnect on unplug. Passed.
- Bug found in the log: the first request (`GET deviceId`) got its reply 3.0 s late, 11 ms after the 3 s timeout. Replies carry no request id, so the stale reply was matched to the next request and the initial reads were shifted by one (sensitivity/type/power got wrong values, "Bad decimal"/"Bad uint32"). Why the first reply took >3 s: unknown (unit or Android USB layer).
- Fix in +2: after a timeout the client holds the next request for 1 s and drops lines arriving meanwhile (log tag RX-LATE); a timed-out initial read is retried once. Tests added for both. Also: debug log screen has a Save button (file picker, `radprolink-log-YYYYMMDD-HHMMSS.txt`), user request.
- The unit's reply to `GET tubeType` was `UT334A` in the shifted data only as a mapping guess; verify real values in the +2 log (sensitivity looked like 68.270, tube type, power, timezone 0.0).
