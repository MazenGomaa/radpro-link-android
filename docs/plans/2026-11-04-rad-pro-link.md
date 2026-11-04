# Rad Pro Link Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A Flutter Android app, "Rad Pro Link", that connects to the UT334A (Rad Pro firmware) over USB OTG, shows live readings, logs them on the phone (also with the screen off), shows and exports history, imports the unit's own datalog, and offers the device controls the serial protocol has.

**Architecture:** Pure-Dart protocol layer (line framer, reply parsers, datalog parser) under a `SerialTransport` interface, so all logic is unit-tested against a fake transport. A single `RadProClient` serialises requests; a `DeviceService` owns connection state and the 1 s poller; a `LogRecorder` writes readings to SQLite and runs under an Android foreground service. UI reads services through `ChangeNotifier`s. Every screen has a route to the in-app debug log (Copy button).

**Tech Stack:** Flutter 3.47.7 / Dart 3.13.5 (installed); packages `usb_serial`, `sqflite`, `sqflite_common_ffi` (dev, tests), `path`, `path_provider`, `fl_chart`, `share_plus`, `flutter_foreground_task`. Add each with `flutter pub add <name>` (latest compatible) in the task that first needs it.

**Spec:** No separate spec. The decisions are the user's answers from 2026-11-04 (recorded in `../../CLAUDE.md` rules and in this plan's Global Constraints), plus the protocol in `../../../radpro/docs/comm.md` and `../../../radpro/platform.io/src/peripherals/comm.c`.

## Global Constraints

- App name **Rad Pro Link**, Android package id **`com.mazengomaa.radprolink`**. Project lives in `android-app/` (Flutter project root = `android-app/`).
- Serial: `usb_serial` package, 115200 8N1, no flow control. USB device filter: CH340 vendor id `0x1A86` (6790). The CH340G product id on this unit is **unknown**: do not filter on it; the debug log must print VID/PID of every listed device.
- Every request is ASCII + `\r\n`; every reply is one line ending `\r\n`, starting `OK` or `ERROR`. One request in flight at a time.
- Live poll every **1 s**: `GET tubeRate`, `GET tubePulseCount`, `GET deviceBatteryVoltage`, `GET deviceTime`. Read once on connect: `GET deviceId`, `GET tubeSensitivity`, `GET tubeType`, `GET devicePower`, `GET deviceTimeZone`.
- Logging continues with the screen off: Android **foreground service** (type `connectedDevice`) with a persistent notification.
- Storage: **SQLite** (`sqflite`). CSV is produced only on export.
- Dose unit chosen **when a log session starts**: `cpm only`, `µSv/h`, `µGy/h`; stored per session; cpm always shown. Dose rate = cpm ÷ `tubeSensitivity`. µGy/h uses the same number as µSv/h (label only).
- History: rate-over-time chart, session stats, raw table; CSV export via share sheet.
- Device datalog (`GET datalog`) is **imported as History sessions** (source `device`), one per unit logging session; re-imports skip records already stored.
- Controls: sync time + time zone from phone, power on/off, erase unit datalog (`RESET datalog`, confirm dialog), set tube time / pulse count.
- **Tests on the phone go only through debug APKs** (no phone on the PC: no `flutter run`, no adb). Build: `flutter build apk --debug`; output `build/app/outputs/flutter-apk/app-debug.apk`; bump `version:` build number in `pubspec.yaml` for every APK; send it to the user with SendUserFile. Then **stop and wait** for the user's test report + pasted debug log.
- Debug log: in-memory ring buffer, **2000 lines**, each `HH:mm:ss.SSS <tag> <text>`; logs every TX/RX line, USB events, state changes, errors. Screen with **Copy** (whole log to clipboard) and **Clear**.
- Never assume: anything this plan leaves open that changes behaviour the user sees → ask the user. Log decisions and APK test results in `docs/notes.md` (dated).
- Commits: only after the user has said commits are OK for this plan (ask once before Task 1).

## Review Focus

1. **Unplug mid-request or mid-datalog download** → the pending request fails within the inactivity timeout, state goes to `disconnected`, no partial datalog is imported, the app does not hang. (Tests in Task 2 and Task 5.)
2. **Pulse count goes backwards** (wrap at 2³², or user did `SET tubePulseCount` during a log) → uint32 wrap handled; a reset gives a `null` rate for that interval, never a huge or negative cpm. (Tests in Task 4.)
3. **Noise / partial line on the serial link** (e.g. bytes at plug-in) → the framer drops lines that don't start with `OK` or `ERROR` and the pending request is still answered. (Test in Task 1.)
4. **App killed or phone rebooted while logging** → on next start, open sessions are closed with `ended_at` = last reading time. (Test in Task 3.)
5. **Unit clock invalid** (device time before 2020-01-01) → phone sessions use phone time as the primary timestamp; datalog import still imports but marks the session `clock_suspect = 1` and the History row shows a warning. (Tests in Task 3 and Task 5.)

---

## File Structure (`android-app/`)

| File | Responsibility |
|---|---|
| `lib/main.dart` | App entry, service wiring, `MaterialApp` |
| `lib/debug/debug_log.dart` | `DebugLog` ring buffer (`ChangeNotifier`) |
| `lib/debug/debug_log_screen.dart` | Log view, Copy, Clear |
| `lib/protocol/line_framer.dart` | Bytes → reply lines |
| `lib/protocol/replies.dart` | `RadProReply`, value parsers, `DeviceInfo` |
| `lib/protocol/datalog.dart` | `GET datalog` payload → records/sessions |
| `lib/device/serial_transport.dart` | `SerialTransport` interface + `UsbSerialTransport` |
| `lib/device/radpro_client.dart` | Serial request queue, timeouts |
| `lib/device/device_service.dart` | Connection state, connect-time reads, 1 s poller, controls |
| `lib/model/models.dart` | `LiveReading`, `DoseUnit`, `Session`, `Reading` |
| `lib/data/app_database.dart` | SQLite schema + queries |
| `lib/logging/log_recorder.dart` | Session start/stop, writes readings, foreground service |
| `lib/history/stats.dart` | Rates from pulse counts, `SessionStats` + `computeStats` |
| `lib/history/csv_export.dart` | Session → CSV text |
| `lib/datalog/datalog_importer.dart` | Download + import device datalog |
| `lib/ui/live_screen.dart`, `controls_screen.dart`, `history_screen.dart`, `session_screen.dart` | Screens |
| `test/fakes/fake_transport.dart` | Scriptable `SerialTransport` for tests |
| `docs/dev.md` | Build/test commands and APK procedure (linked from `CLAUDE.md`) |

---

### Task 1: Project scaffold, debug log, protocol framing and parsers

**Files:**
- Create: Flutter project in `android-app/` (`flutter create --org com.mazengomaa --project-name radprolink --platforms android .`), then set the label to `Rad Pro Link` in `android/app/src/main/AndroidManifest.xml` and `applicationId` `com.mazengomaa.radprolink` in `android/app/build.gradle(.kts)`.
- Create: `lib/debug/debug_log.dart`, `lib/protocol/line_framer.dart`, `lib/protocol/replies.dart`, `docs/dev.md`
- Modify: `CLAUDE.md` (add a 3-line "Build & test" pointer to `docs/dev.md`; keep the file small)
- Test: `test/protocol/line_framer_test.dart`, `test/protocol/replies_test.dart`, `test/debug/debug_log_test.dart`

**Interfaces:**
- Produces:
  - `class DebugLog extends ChangeNotifier { DebugLog({int capacity = 2000, DateTime Function()? clock}); void add(String tag, String text); List<String> get lines; String exportText(); void clear(); }` and a global `final debugLog = DebugLog();`
  - `class LineFramer { void addBytes(List<int> bytes); Stream<String> get lines; }`: emits each line without `\r\n`, only if it starts with `OK` or `ERROR`; other lines go to `debugLog.add('RX-DROP', …)`.
  - `class RadProReply { final bool ok; final String value; }` and `RadProReply parseReply(String line)` (`value` = text after `OK ` or `''`).
  - `double parseDecimal(String v)`, `int parseUInt32(String v)` (throw `FormatException` on bad input).
  - `class DeviceInfo { final String hardware; final String software; final String? uid; }` and `DeviceInfo parseDeviceId(String value)`.

- [ ] **Step 1: Scaffold** with the `flutter create` command above; add `usb_serial` now (`flutter pub add usb_serial`) so the Android build config is settled early. Run `flutter analyze`: expect no issues.
- [ ] **Step 2: Write the failing tests**

```dart
// line_framer_test.dart
test('splits on CRLF across chunks', () async {
  final f = LineFramer(); final out = <String>[]; f.lines.listen(out.add);
  f.addBytes('OK 14'.codeUnits); f.addBytes('2.857\r\nOK 15'.codeUnits); f.addBytes('00\r\n'.codeUnits);
  await pumpEventQueue();
  expect(out, ['OK 142.857', 'OK 1500']);
});
test('drops noise lines, keeps replies', () async {
  final f = LineFramer(); final out = <String>[]; f.lines.listen(out.add);
  f.addBytes([0xFF, 0x00, 0x13, 0x0D, 0x0A, ...'ERROR\r\n'.codeUnits]);
  await pumpEventQueue();
  expect(out, ['ERROR']);
});
test('handles a 200 kB single line', () async { /* 'OK time,tubePulseCount' + 10000 records, one CRLF → exactly 1 line, same length */ });

// replies_test.dart
expect(parseReply('OK 1.421').value, '1.421');  expect(parseReply('OK').ok, isTrue);
expect(parseReply('ERROR').ok, isFalse);
expect(parseUInt32('4294967295'), 4294967295);  expect(() => parseUInt32('-1'), throwsFormatException);
final d = parseDeviceId('UNI-T UT334A;Rad Pro 3.1.2test2/en;0a1b2c');
expect([d.hardware, d.software, d.uid], ['UNI-T UT334A', 'Rad Pro 3.1.2test2/en', '0a1b2c']);
expect(parseDeviceId('UNI-T UT334A;Rad Pro 3.1.2test2/en').uid, isNull);

// debug_log_test.dart
// capacity 3, add 5 lines → lines.length == 3, first is the 3rd added; line format matches r'^\d\d:\d\d:\d\d\.\d{3} TX GET deviceId$'
```

- [ ] **Step 3: Run** `flutter test test/protocol test/debug`: expect FAIL (undefined symbols).
- [ ] **Step 4: Implement** the three files to the interfaces above. `LineFramer` buffers bytes as Latin-1 text and keeps the partial tail between chunks.
- [ ] **Step 5: Run** `flutter test`: expect all PASS; `flutter analyze`: no issues.
- [ ] **Step 6: Write `docs/dev.md`**: `flutter test`, single test `flutter test test/protocol/line_framer_test.dart --plain-name "drops noise lines"`, `flutter analyze`, `flutter build apk --debug`, APK path, version-bump rule, "send with SendUserFile, then wait for the user's log". Link it from `CLAUDE.md`.
- [ ] **Step 7: Commit** (if approved): `feat: scaffold Rad Pro Link, debug log, protocol framing`

### Task 2: Transport, request client, device service, live screen → **APK 1**

**Files:**
- Create: `lib/device/serial_transport.dart`, `lib/device/radpro_client.dart`, `lib/device/device_service.dart`, `lib/model/models.dart`, `lib/debug/debug_log_screen.dart`, `lib/ui/live_screen.dart`, `test/fakes/fake_transport.dart`
- Create: `android/app/src/main/res/xml/device_filter.xml` (`<usb-device vendor-id="6790" />`); Modify `AndroidManifest.xml`: `USB_DEVICE_ATTACHED` intent-filter + meta-data on the main activity.
- Modify: `lib/main.dart`
- Test: `test/device/radpro_client_test.dart`, `test/device/device_service_test.dart`

**Interfaces:**
- Consumes: `LineFramer`, `parseReply`, `parseDecimal`, `parseUInt32`, `parseDeviceId`, `debugLog` (Task 1).
- Produces:
  - `abstract class SerialTransport { Stream<Uint8List> get input; Future<void> write(Uint8List data); Future<void> close(); }`
  - `class UsbSerialTransport implements SerialTransport { static Future<UsbSerialTransport?> openFirst(); }`: lists devices (logs VID/PID/name of each), opens the first with VID `0x1A86`, sets 115200/8/1/none, DTR/RTS off.
  - `class RadProClient { RadProClient(SerialTransport t, {Duration inactivityTimeout = const Duration(seconds: 3)}); Future<RadProReply> request(String command); bool get busy; void dispose(); }`: queue, one in flight; timeout restarts whenever any byte arrives (so long datalog lines don't time out); throws `RadProTimeout` / `RadProClosed`.
  - `enum ConnState { disconnected, connecting, connected }`
  - `class LiveReading { final DateTime phoneTime; final int? deviceTime; final double rateCpm; final int pulseCount; final double batteryV; }`
  - `enum DoseUnit { cpm, uSvh, uGyh }` with `String get label` (`'cpm'`, `'µSv/h'`, `'µGy/h'`)
  - `class DeviceService extends ChangeNotifier { DeviceService({Future<SerialTransport?> Function() opener, Duration pollInterval = const Duration(seconds: 1)}); ConnState get state; DeviceInfo? get info; double? get sensitivity; String? get tubeType; bool? get poweredOn; double? get timeZone; LiveReading? get latest; Stream<LiveReading> get readings; Future<void> connect(); Future<void> disconnect(); RadProClient? get client; }`: on 3 consecutive request failures → `disconnect()`. Poll tick is skipped (not queued) while `client.busy`.

- [ ] **Step 1: Write the failing tests** (with `FakeTransport` that maps request line → scripted reply bytes, can stay silent, and can "unplug" by closing `input`):

```dart
test('one request in flight, replies matched in order', ...)   // two requests; fake answers in order; both resolve with right values
test('ERROR reply resolves with ok=false', ...)
test('silent device → RadProTimeout after 3 s inactivity', ...) // use fake_async
test('slow long reply does not time out while bytes keep arriving', ...) // 1 byte every 1 s for 10 s → resolves
test('unplug mid-request → RadProClosed, later requests fail fast', ...)
// device_service_test.dart
test('connect reads id/sensitivity/type/power/tz, then emits a LiveReading per second', ...) // fake_async: elapse 3 s → 3 readings, rateCpm 142.857
test('3 failed polls → state disconnected', ...)
test('poll skipped while client busy', ...)
```

- [ ] **Step 2: Run** `flutter test test/device`: expect FAIL.
- [ ] **Step 3: Implement** the files to the interfaces above (`flutter pub add fake_async --dev` if not present).
- [ ] **Step 4: Run** `flutter test`: expect PASS.
- [ ] **Step 5: Build the live screen + debug log screen**: live screen shows state, device info, cpm (large), dose rate in µSv/h (for now; per-session unit comes in Task 3), pulse count, battery V, device time; Connect/Disconnect button; auto-connect on USB attach (`UsbSerial.usbEventStream`); app-bar icon → debug log screen (Copy, Clear). Run `flutter analyze`.
- [ ] **Step 6: Build APK 1** (`flutter build apk --debug`, version `1.0.0+1`), send with SendUserFile, and give the user this checklist: install; plug unit; allow USB permission; live values update each second; unplug → "disconnected"; replug → reconnects; open debug log → Copy → paste here. **Stop and wait for the report.** Log the result in `docs/notes.md`.
- [ ] **Step 7: Commit** (if approved): `feat: USB serial client, device service, live screen (APK 1)`

### Task 3: SQLite store and log sessions in the foreground service → **APK 2**

**Files:**
- Create: `lib/data/app_database.dart`, `lib/logging/log_recorder.dart`
- Modify: `lib/ui/live_screen.dart` (Start/Stop log; unit picker shown at Start), `AndroidManifest.xml` (permissions `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_CONNECTED_DEVICE`, `POST_NOTIFICATIONS`, `WAKE_LOCK`; service declaration as `flutter_foreground_task` requires, `foregroundServiceType="connectedDevice"`), `lib/main.dart`
- Test: `test/data/app_database_test.dart`, `test/logging/log_recorder_test.dart`

**Interfaces:**
- Consumes: `DeviceService.readings`, `DeviceService.info`, `DeviceService.sensitivity`, `LiveReading`, `DoseUnit` (Task 2).
- Produces:
  - Schema: `sessions(id INTEGER PK, source TEXT 'phone'|'device', started_at INTEGER ms, ended_at INTEGER ms NULL, dose_unit TEXT, sensitivity REAL NULL, device_uid TEXT NULL, clock_suspect INTEGER 0/1)`; `readings(id INTEGER PK, session_id INTEGER, t_ms INTEGER, device_time INTEGER NULL, pulse_count INTEGER, rate_cpm REAL NULL, battery_v REAL NULL)`; index `readings(session_id, t_ms)`; unique index `readings(session_id, device_time)` for device sessions.
  - `class Session {…fields above…}`, `class Reading {…fields above…}` in `models.dart`.
  - `class AppDatabase { static Future<AppDatabase> open({String? path}); Future<int> createSession(Session s); Future<void> endSession(int id, int endedAtMs); Future<void> addReading(Reading r); Future<List<Session>> sessions(); Future<List<Reading>> readings(int sessionId); Future<void> deleteSession(int id); Future<int> closeDanglingSessions(); }`: `closeDanglingSessions` sets `ended_at` = max `t_ms` of that session (or `started_at` if none) and returns how many it closed.
  - `class LogRecorder extends ChangeNotifier { LogRecorder(DeviceService d, AppDatabase db); bool get recording; int? get sessionId; DoseUnit? get unit; Future<void> start(DoseUnit unit); Future<void> stop(); }`: `start` starts the foreground service (notification "Rad Pro Link: logging, <n> readings") and subscribes to readings; disconnect while recording keeps the session open and resumes writing on reconnect; `stop` ends the session and stops the service.

- [ ] **Step 1: Write the failing tests** (database via `sqflite_common_ffi` in-memory: `flutter pub add sqflite_common_ffi --dev`; first confirm a trivial ffi test runs on this Windows PC; if it can't load SQLite, stop and ask the user):

```dart
test('create session, add readings, read back in t_ms order', ...)
test('closeDanglingSessions sets ended_at to last reading time', ...) // session with readings at 1000, 2000, no end → ended_at 2000; returns 1
test('recorder writes one row per LiveReading with the chosen unit and sensitivity', ...) // fake DeviceService stream, 3 readings → 3 rows, session.dose_unit 'uGyh'
test('phone session timestamps use phone time even if device time < 2020', ...) // t_ms from phoneTime; device_time stored raw
```

- [ ] **Step 2: Run** `flutter test test/data test/logging`: expect FAIL.
- [ ] **Step 3: Implement** (`flutter pub add sqflite path path_provider flutter_foreground_task`). The foreground service only keeps the process alive (no task-handler isolate); serial and DB stay in the main isolate. Call `closeDanglingSessions()` at app start and `debugLog` how many were closed.
- [ ] **Step 4: Run** `flutter test`: expect PASS; `flutter analyze` clean.
- [ ] **Step 5: Build APK 2** (`1.0.0+2`), send it, checklist: grant notification permission; start a log choosing µGy/h; notification visible; **screen off for 10 minutes**; screen on → reading count grew by ≈600; unplug/replug during logging → same session continues; Stop; Copy debug log. **Stop and wait.** Log the result.
- [ ] **Step 6: Commit** (if approved): `feat: SQLite sessions and background logging (APK 2)`

### Task 4: Stats, history screens, CSV export → **APK 3**

**Files:**
- Create: `lib/history/stats.dart`, `lib/history/csv_export.dart`, `lib/ui/history_screen.dart`, `lib/ui/session_screen.dart`
- Modify: `lib/main.dart` (bottom nav: Live / History / Controls), `lib/ui/live_screen.dart` (dose rate shown in the recording session's unit; cpm-only hides it)
- Test: `test/history/stats_test.dart`, `test/history/csv_export_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `Session`, `Reading`, `DoseUnit` (Task 3).
- Produces:
  - `int pulseDelta(int prev, int next)`: `(next - prev) & 0xFFFFFFFF`, but returns `-1` if the delta is > 2³¹ (treated as a reset).
  - `double? rateBetween(Reading a, Reading b)`: cpm from pulse delta over `device_time` difference if both are present and > 0 apart, else over `t_ms` difference; `null` on reset or dt ≤ 0.
  - `class SessionStats { final Duration duration; final int totalCounts; final double? avgCpm; final double? maxCpm; final double? doseTotal; }` and `SessionStats computeStats(Session s, List<Reading> r)`: `totalCounts` sums valid deltas; `avgCpm` = totalCounts / covered minutes; `maxCpm` = max of `rate_cpm` or `rateBetween`; `doseTotal` (µSv or µGy) = totalCounts / (sensitivity × 60), `null` for `cpm` unit or missing sensitivity.
  - `String sessionToCsv(Session s, List<Reading> r)`: header `phone_time_iso,device_time,pulse_count,rate_cpm,dose_rate,battery_v`; `dose_rate` header suffix `_uSv_h` / `_uGy_h`, column omitted for cpm; `.` decimal separator.

- [ ] **Step 1: Write the failing tests**

```dart
expect(pulseDelta(4294967290, 5), 11);           // wrap
expect(pulseDelta(1000, 10), -1);                // reset by SET tubePulseCount
expect(rateBetween(r(t:0, dev:100, pc:0), r(t:60000, dev:160, pc:150)), 150.0);
expect(rateBetween(r(t:0, dev:100, pc:1000), r(t:60000, dev:160, pc:10)), isNull);
// computeStats: 3 readings 60 s apart, pc 0,150,300, sensitivity 150, unit uSvh → totalCounts 300, avgCpm 150, doseTotal closeTo(0.0333, 1e-4)
// computeStats with unit cpm → doseTotal null
// sessionToCsv: header line exact; 2 rows; uGy unit → 'dose_rate_uGy_h'; cpm unit → 5 columns
```

- [ ] **Step 2: Run** `flutter test test/history`: expect FAIL.
- [ ] **Step 3: Implement** stats + CSV.
- [ ] **Step 4: Run** `flutter test`: expect PASS.
- [ ] **Step 5: Build the screens** (`flutter pub add fl_chart share_plus`): History list (date, duration, source phone/device, unit, warning icon if `clock_suspect`, swipe to delete with confirm); Session screen with three tabs: **Chart** (cpm and, unless cpm-only, dose rate vs time; pinch zoom/pan), **Stats**, **Table**; Export button → CSV file in the temp dir → share sheet. `flutter analyze` clean.
- [ ] **Step 6: Build APK 3** (`1.0.0+3`), send, checklist: open the APK-2 session; chart, stats and table look right; export CSV to Files/Drive and open it; Copy debug log. **Stop and wait.** Log the result.
- [ ] **Step 7: Commit** (if approved): `feat: history, stats, chart, CSV export (APK 3)`

### Task 5: Device datalog download and import

**Files:**
- Create: `lib/protocol/datalog.dart`, `lib/datalog/datalog_importer.dart`
- Modify: `lib/ui/history_screen.dart` ("Download from unit" button, progress = bytes received, Cancel)
- Test: `test/protocol/datalog_test.dart`, `test/datalog/datalog_importer_test.dart`

**Interfaces:**
- Consumes: `RadProClient`, `DeviceService` (Task 2), `AppDatabase`, `Session`, `Reading` (Task 3), `rateBetween` (Task 4).
- Produces:
  - `class DatalogRecord { final int time; final int pulseCount; }`
  - `List<List<DatalogRecord>> parseDatalog(String value)`: `value` is the text after `OK `; first field list must be `time,tubePulseCount` (else `FormatException`); an empty record (`;;`) starts a new session; records before the first `;;` form their own session; empty sessions are dropped.
  - `class DatalogImporter { DatalogImporter(DeviceService d, AppDatabase db); Future<ImportResult> downloadAndImport({void Function(int bytes)? onProgress}); }` with `class ImportResult { final int sessionsAdded; final int recordsAdded; final int recordsSkipped; }`. Sends `GET datalog` (no arguments). Device sessions are keyed by device UID + first record time; a record already stored for that UID and `device_time` is skipped. `rate_cpm` is filled from `rateBetween`. A session whose first time is before 2020-01-01 gets `clock_suspect = 1`. Nothing is written if the request fails (unplug/timeout).

- [ ] **Step 1: Write the failing tests**

```dart
expect(parseDatalog('time,tubePulseCount;;1690000000,1542;1690000060,1618;1690000120,1693'),
  [[rec(1690000000,1542), rec(1690000060,1618), rec(1690000120,1693)]]);
expect(parseDatalog('time,tubePulseCount;;1,5;2,6;;10,7').length, 2);
expect(parseDatalog('time,tubePulseCount'), isEmpty);
expect(() => parseDatalog('foo,bar;;1,2'), throwsFormatException);
// importer with FakeTransport:
test('imports 2 sessions, rates filled, source device', ...)
test('second import of same log → recordsAdded 0, recordsSkipped == total', ...)
test('unplug during download → throws, database unchanged', ...)
test('session starting 1970 → clock_suspect 1', ...)
```

- [ ] **Step 2: Run** `flutter test test/protocol/datalog_test.dart test/datalog`: expect FAIL.
- [ ] **Step 3: Implement.** While downloading, `DeviceService` polling skips (client busy, Task 2), and the live screen shows "Downloading from unit". If a phone log is recording, show a note that live logging is paused during the download.
- [ ] **Step 4: Run** `flutter test`: expect PASS.
- [ ] **Step 5: Commit** (if approved): `feat: import unit datalog into history`

### Task 6: Device controls → **APK 4**

**Files:**
- Create: `lib/ui/controls_screen.dart`
- Modify: `lib/device/device_service.dart` (control methods)
- Test: `test/device/controls_test.dart`

**Interfaces:**
- Consumes: `DeviceService`, `RadProClient` (Task 2).
- Produces (each returns `true` on `OK`, `false` on `ERROR`, throws on timeout/closed; each refreshes the matching cached field):
  - `Future<bool> syncTime(DateTime now, Duration offset)` (UI passes `DateTime.now()` and its `timeZoneOffset`): `SET deviceTime <now unix seconds>` then `SET deviceTimeZone <offset>`, offset = `offset.inMinutes / 60` formatted with up to 2 decimals, trailing zeros trimmed but at least one decimal (`2.0`, `5.5`, `5.75`, `-3.5`).
  - `Future<bool> setPower(bool on)`: `SET devicePower 1|0`
  - `Future<bool> eraseDatalog()`: `RESET datalog`
  - `Future<bool> setTubeTime(int seconds)`, `Future<bool> setTubePulseCount(int count)`: validated 0…4294967295 before sending (out of range → `ArgumentError`, nothing sent).

- [ ] **Step 1: Write the failing tests**: exact TX lines for each method, e.g. `syncTime(DateTime.utc(2026,11,4,12), Duration(hours: 2))` → `SET deviceTime <unix>` then `SET deviceTimeZone 2.0` (compute the unix value in the test with `millisecondsSinceEpoch ~/ 1000`); `ERROR` → `false`; `setTubePulseCount(4294967296)` → `ArgumentError` and no TX.
- [ ] **Step 2: Run** `flutter test test/device/controls_test.dart`: expect FAIL.
- [ ] **Step 3: Implement** methods + Controls screen: device info card (id, software, UID, tube, sensitivity, power, unit clock vs phone clock difference); buttons: **Sync time & zone**; **Power on/off** toggle; **Set tube time / pulse count** (numeric dialogs); **Erase unit datalog**: dialog "Erase all records stored in the unit? This cannot be undone. Download them first from History if you need them." with Cancel / Erase. Every result shown as a snackbar and logged.
- [ ] **Step 4: Run** `flutter test`: expect PASS; `flutter analyze` clean.
- [ ] **Step 5: Build APK 4** (`1.0.0+4`), send, checklist: Download from unit → sessions appear in History, re-download adds 0; Sync time → unit clock matches the phone; power off/on; set tube time to its current value (no change); Erase only if the user wants it; Copy debug log. **Stop and wait.** Log the result.
- [ ] **Step 6: Commit** (if approved): `feat: device controls (APK 4)`
