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
