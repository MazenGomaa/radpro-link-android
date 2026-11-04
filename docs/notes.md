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
