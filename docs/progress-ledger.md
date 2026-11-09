# SDD ledger — plan: docs/plans/2026-11-04-rad-pro-link.md
Pre-flight: Task1 produces framer/parsers/DebugLog -> consumed by Task2; Task2 DeviceService/client -> Tasks 3,5,6; Task3 AppDatabase/models -> 4,5; Task4 rateBetween -> 5. Names consistent in Interfaces blocks; no conflicts found.
Spec: none separate (decisions in CLAUDE.md + plan Global Constraints).
Ruling: no git worktree; work in place in android-app/ on main — android-app/ is untracked, user wants all work inside it and approved a commit per task — cost if wrong: commits land on main of the private repo.
Ruling: skill scripts (task-start/task-done) write to repo-root .superpowers/, outside android-app/ (rule 5) — ledger kept here in docs/progress-ledger.md, tasks read from the plan directly, test results recorded by hand — cost if wrong: none.
Task 1: complete (flutter test → 9/9 pass, flutter analyze clean)
Ruling: usb_serial 0.5.2 does not build with AGP 9.1 (jcenter(), AGP 4.1 buildscript) — vendored a patched copy in third_party/usb_serial (only android/build.gradle changed) and used it as a path dependency — cost if wrong: copy must be maintained/replaced if the package is updated.
Task 2: complete (flutter test → 20/20 pass, flutter analyze clean; APK 1 1.0.0+1 built, awaiting user test report)
Ruling: debug APK too large to send (144 MB > 30 MiB) — APKs are release split-per-ABI (debug-signed), per user's pointer to RFwalker — cost if wrong: release build lacks debug-mode asserts; in-app debug log unaffected.
Task 2 (follow-up): late-reply settle + initial-read retry + Save log button; 23/23 tests; 1.0.0+2 sent (arm64), awaiting report
Task 2 (follow-up 2): deviceId last/no retry + RX-PART diagnostics; 25/25 tests; 1.0.0+3 sent (arm64), awaiting log
Task 2 (follow-up 3): CH340 full-packet quirk -> kick after 500 ms silence; 28/28 tests; 1.0.0+4 sent (arm64), awaiting log
Task 2: ACCEPTED by user log (1.0.0+4, kick fix confirmed). Next: Task 3
Task 3 Ruling: LogRecorder takes a `ReadingSource` interface (DeviceService implements it) and a `BackgroundService` interface instead of the concrete DeviceService/plugin — lets the tests run without timers or the plugin; same behaviour — cost if wrong: none.
Task 3 Ruling: no unique index on readings(session_id, device_time) — phone sessions store the unit clock raw and two polls can land in the same device second, which would reject a reading; Task 5's importer dedupes by checking existing device_time values for that session — cost if wrong: import slightly slower.
Task 3: complete (flutter test -> 37/37 pass, flutter analyze clean; sqflite_common_ffi runs on this Windows PC). APK 2 = 1.0.0+5 sent (arm64), awaiting user test report.
SESSION END 2026-11-04: Tasks 1-3 done and committed (43337a1); APK 2 (1.0.0+5) sent, awaiting user report. Resume at: read the APK 2 log, then Task 4.
Ruling (2026-11-04, user: "start next tasks, then we start unit tests"): Tasks 4-6 implemented back to back without the per-task APK stops; one combined test APK at the end (APK 2 report still pending, covered by that APK too) - cost if wrong: a bug found on the phone may span several tasks.
Task 4 Ruling: CSV phone_time_iso is UTC ISO 8601 with Z (unambiguous; device_time stays raw unix s); numbers trimmed to <= 6 decimals - cost if wrong: change one line if local time is wanted.
Task 4 Ruling: chart draws rate_cpm (or rateBetween when missing), bucket-mean downsampled to 2000 points (chartRates, tested); dose rate is the right axis of the same line since it is cpm / sensitivity - cost if wrong: zoomed-in detail of long sessions is averaged.
Task 4 Ruling: SessionStats.duration = (ended_at or last reading) - started_at; avgCpm uses only valid (non-reset) intervals; maxCpm per reading = rate_cpm ?? rateBetween - cost if wrong: none (tested).
Task 4 Ruling: no Controls tab until Task 6 (bottom nav Live/History now) - cost if wrong: none.
Task 4: complete (flutter test -> 56/56 pass, flutter analyze clean)
Task 5 Ruling: import asks for the dose unit (same picker as Start log) - the plan stores a unit per session but gives no rule for imported ones; downloadAndImport(unit:) added - cost if wrong: one dialog to remove.
Task 5 Ruling: a downloaded session whose key (UID + first record time) already exists gets only its new records appended (ended_at moved), instead of being skipped - the unit may still be logging into it between imports - cost if wrong: none (tested).
Task 5 Ruling: Cancel discards the reply when it ends (the unit cannot be stopped mid-send); RadProClient.request got an onProgress byte counter for the progress line - cost if wrong: Cancel waits for the unit to finish.
Task 5 Ruling: unknown UID (deviceId read failed) imports with device_uid NULL, matched as NULL for dedupe; logged as DLOG - cost if wrong: re-import after the UID is known duplicates those sessions.
Task 5: complete (flutter test -> 71/71 pass, flutter analyze clean)
Task 6 Ruling: firmware stores whole-hour zones only (rtc.c setDeviceTimeZone: (int)(value + 12)); SET deviceTimeZone keeps the plan's format, the cached zone and the UI use unitTimeZoneHours() and a non-whole-hour phone offset gets a confirm dialog explaining it - cost if wrong: none for whole-hour zones.
Task 6 Ruling: controls throw StateError when disconnected and are disabled while a datalog download runs; tube-time dialog is pre-filled from GET tubeTime, pulse-count dialog from the last live reading - cost if wrong: none.
Task 6: complete (flutter test -> 80/80 pass, flutter analyze clean)
Final review: self-review (no subagent spawned: tool policy says spawn only when the user asks). Fixed: chart maxY when all rates are 0. Minor (deferred): CSV column phone_time_iso holds unit time for imported (device) sessions.
Review 2026-11-05: whole-app review, 18 findings fixed on review/whole-app (125 tests), APK 1.0.0+11.
# SDD ledger — plan: docs/plans/2026-11-08-multi-device-settings-picker.md (appended below the earlier plan)
Pre-flight (2026-11-09, plan 2026-11-08): T1 AppSettings/SettingsStore -> T2 (settings in client/service/importer), T3 (screen), T4 (generic values), T7 (registry); T4 ConnectionProfile -> T5 open(), T7; T5 UsbDeviceRef -> T7, T8, T9; T6 unsupported -> T9 UI. Names consistent; no conflicts.
Ruling: executing Native (user, 2026-11-09), in place on main in android-app/ (same as the earlier plan; rule 5) — cost if wrong: commits land on main.
Task 1 Ruling: AppSettings.defaults is `static final` (not const) and per-key change is `withValue(key, v)` instead of a 25-parameter copyWith; SettingSpec gained `alternative` (a valid non-default value, for the round-trip test) and `appSettingSpecs` is a getter (clockValidFrom max = today) — cost if wrong: none.
Task 1: complete (flutter test -> 135/135 pass, flutter analyze clean)
Task 2 Ruling: DeviceService's settings callback is optional (defaults to AppSettings.defaults) and DatalogImporter takes optional attempts/clockValidFrom/futureSlack defaulting to AppSettings.defaults; main.dart/home_shell/LogRecorder pass the live values from the SettingsStore in Task 3 (where the store is loaded) — cost if wrong: none.
Task 2: complete (flutter test -> 141/141 pass, flutter analyze clean)
Task 3 Ruling: baud is a number field (1200..3000000) instead of list+custom; reset confirm via dialog; SettingsScope (InheritedNotifier) carries the store to screens (dose-unit dialog lists the default first, HomeShell pushes importer/recorder values) — cost if wrong: none.
Task 3: complete (flutter test -> 148/148 pass, analyze clean); APK 1.0.0+12 (arm64 19.3 MB) sent, awaiting user log
Task 3: APK +12 ACCEPTED by user log 2026-11-09 (2 s polls after reconnect). UI redesign requested (look, expanding sections, explicit Save) before Part 2.
Task 3 (follow-up): Ruling: settings UI redesigned per user choice 2026-11-09 (sub-page per group, edit dialog with Save disabled while invalid, "Saved. Applies on the next connect" message, resets in the overflow menu, clock date via date picker) — user picked both options in a question, taken as the plan OK — cost if wrong: one more UI pass.
Task 3 (follow-up): Ruling: this rebuild is 1.0.0+13, so the picker APK (plan Task 9) becomes +14 — every APK needs a new build number (docs/dev.md) — cost if wrong: none.
Task 3 (follow-up): flutter test -> 152/152 pass, analyze clean; APK 1.0.0+13 sent, awaiting user check
Task 3 (follow-up): APK +13 ACCEPTED by user 2026-11-09 ("All fine"). Part 1 done; starting Part 2 (Task 4).
Task 4 Ruling: profile JSON uses the Settings keys and validates through the same SettingSpecs (new SettingSpec.accept returns null on bad input); fromJson takes a fallback profile per key; profile also has withValue/valueOf for the shared edit UI (Task 9) — cost if wrong: none.
Task 4: complete (flutter test -> 159/159 pass, analyze clean)
Task 5 Ruling: UsbDeviceRef.matches accepts a missing serial on one side (Android hides the serial until permission is granted); refs gain toJson/fromJson + idText for the registry/picker; interim main.dart opens list().first with presetFor and drops the CH340 vid filter until Task 8 (no APK in between) — cost if wrong: none.
Task 5: complete (flutter test -> 166/166 pass, analyze clean)
Task 6 Ruling: widget tests cover the Controls rows (Tube, Sensitivity, Unit time zone); the Live tube line is a pure function tubeLine() tested directly (LiveScreen needs recorder+db) — cost if wrong: none.
Task 6: complete (flutter test -> 172/172 pass, analyze clean)
Task 7 Ruling: the opened link carries its device and profile (SerialTransport.device/.profile getters; FakeTransport has settable fields) instead of a new opener return type, so the 40+ existing `opener: (_) async => t` tests stay; kick on/after/command come from the profile, kick collect/settle/max and timeouts stay global; opener composition is usbOpener(registry, lister, open) in device_registry.dart (testable with fakes); Bluetooth type -> USB not opened (logged); profiles stored as JSON under device.profile.<key> with the ref, so Settings can list them — cost if wrong: none.
Task 7: complete (flutter test -> 185/185 pass, analyze clean)
Task 8 Ruling: attachPolicy also takes `open` (the device of the open link, DeviceService.currentRef) since the detach rule needs it; with nothing remembered, connect picks the first listed USB device, which may be a non-serial device (create() then fails and is logged) — the picker (Task 9) is the way to choose; decimal filter ids checked: 6790, 1155/22336, 1027, 4292, 1659 — cost if wrong: one failed open in the log.
Task 8: complete (flutter test -> 194/194 pass, analyze clean)
Task 9 Ruling: APK is 1.0.0+14 (see Task 3 follow-up); "badge tap opens the sheet" is tested on the public ConnectionBadge(onTap) widget (HomeShell needs recorder+db); picker closes after a tap; a remembered device that is not attached is still listed (with Forget); Settings: group pages and device-profile pages share one _SpecListPage; Connection and Link timing pages say their values are the starting values for a new device (a used device keeps its own profile); profile page has "Reset to preset" — cost if wrong: one UI pass.
Task 9: flutter test -> 207/207 pass, analyze clean; APK 1.0.0+14 (arm64 18.6 MB) sent, awaiting user log
Task 9 (follow-up): +14 log OK (CH340 preset kick=on, polls, sync, datalog); user saw no Forget (device never picked). Ruling: +15 adds the hint line and PICK log lines (user asked 2026-11-09) — cost if wrong: none. flutter test -> 209/209, analyze clean. APK +15 sent; user tests next session.
Task 10: README (supported devices table, picker, settings, profiles) and CLAUDE.md Next-session updated 2026-11-09; to re-check after the +15 log.
