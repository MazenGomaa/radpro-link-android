# Multi-device support (Settings + Picker/Profiles) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The app works with any Rad Pro device on any USB serial chip, picked from a list, with every fixed value a setting (Parts 1 and 2 of the approved plan; Bluetooth = Part 3, not here).

**Architecture:** A `SettingsStore` (shared_preferences) holds an immutable `AppSettings` snapshot that is read once per connect and passed into the existing classes by constructor, so tests stay deterministic. A `DeviceRegistry` remembers the connection type, the chosen device and one `ConnectionProfile` per device; profiles start from a preset matched by USB id. `UsbSerialTransport.openFirst()` becomes `open(UsbDeviceRef, ConnectionProfile)`.

**Tech Stack:** Flutter/Dart, `usb_serial` (patched local copy), new `shared_preferences`, existing `fake_async` tests.

**Spec:** `docs/plans/2026-11-05-devices-bluetooth-settings.md` (user decisions 1–5, 2026-11-05; scope for this plan chosen 2026-11-08: Parts 1 and 2 in order, one APK each: +12, +13).

## Global Constraints

- All work and every .md file stay inside `android-app/` (CLAUDE.md rule 5). No `task-start`/`task-done` scripts; append one line per task to `docs/progress-ledger.md`.
- Never assume, ask. Settings ranges (Task 1 table) are shown to the user and confirmed **before** Task 1 code.
- Facts stay in code: command names, uint32 limits, ms per minute, chart tick steps, text formats. Everything else in "What exists today" of the spec is a setting; the default equals today's value, so behaviour without changes is identical.
- Works on other phones: no test phone-specific code, no fixed screen sizes, no single ABI. `uses-feature usb.host` stays `required="false"`; no USB host → picker shows USB as unavailable, no failure.
- CH340 on the UT334A is the regression test for every APK. Existing 125 tests must pass after every task; `flutter analyze` clean.
- Test APK: release, `--split-per-abi`, send only `app-arm64-v8a-release.apk` (under 30 MiB), bump `pubspec.yaml` build number (+12, +13), in-app debug log with Copy (docs/dev.md). No phone on the PC: stop after each APK, wait for the user's pasted log, log result in `docs/notes.md`.
- Changes to settings apply on the next connect, except debug log length (at once).
- No device names in code: behaviour never depends on a model list; the unit is only identified for display from `GET deviceId`.
- `shared_preferences` approved (decision 5); no other new package.

## Review Focus

1. Stored value outside its range or wrong type (old app version, corrupted prefs): load clamps to default for that key only, never throws, other keys survive. (Task 1)
2. Remembered USB device is unplugged or its device name changes after replug (Android renumbers `/dev/bus/usb/...`): match on VID:PID (+ serial if the OS gives one), not on device name. (Task 4)
3. Two USB serial devices attached at once, or a hub/keyboard attach event: only the remembered device (or, with none remembered, the first serial device) opens; other attach/detach events never drop the link. (Task 5)
4. Device answers `ERROR` to an optional GET (tube type, sensitivity, time zone): field hidden, no retry, no error line in the log at WARN level, link not counted as failed. (Task 6)
5. User saves a kick command that is not a `GET`, an empty command, or sets baud 0: rejected in the form with a message; never reaches the transport. (Tasks 1, 3)

---

## File Structure

| File | Responsibility |
|---|---|
| `lib/settings/setting_spec.dart` (new) | `SettingSpec<T>`: key, default, min/max or allowed values, label, help text; `validate`/`clampOrDefault` |
| `lib/settings/app_settings.dart` (new) | Immutable `AppSettings` (all global values), `AppSettings.defaults`, `copyWith`, one spec list |
| `lib/settings/settings_store.dart` (new) | `SettingsStore extends ChangeNotifier`: load/save/reset (group, all) over `SharedPreferences` |
| `lib/device/connection_profile.dart` (new) | `ConnectionProfile` (baud, dataBits, parity, stopBits, dtr, rts, kickEnabled, kickAfter, kickCommand), `presetFor(vid, pid)` |
| `lib/device/device_registry.dart` (new) | `ConnectionType` {usb, bluetooth}, remembered device, per-device profiles, forget; persisted |
| `lib/device/serial_transport.dart` (modify) | `UsbDeviceRef`, `listUsbDevices()`, `UsbSerialTransport.open(ref, profile)`; drop `ch340Vid`/`openFirst` |
| `lib/device/radpro_client.dart` (modify) | Take timing + profile via constructor; `maxKicks` and `kickEnabled` become parameters |
| `lib/device/device_service.dart` (modify) | Opener takes selected device; settings snapshot per connect; `unsupported` field set |
| `lib/datalog/datalog_importer.dart`, `lib/logging/log_recorder.dart`, `lib/debug/debug_log.dart` (modify) | Constants → constructor values from settings |
| `lib/ui/settings_screen.dart` (new) | Grouped form, per-field validation, reset per group/all, "applies on next connect" note |
| `lib/ui/device_picker_sheet.dart` (new) | USB/Bluetooth choice, USB list, tap = connect+remember, Forget, "Bluetooth: coming in the next version" |
| `lib/ui/home_shell.dart`, `lib/main.dart` (modify) | Gear icon, badge opens picker, attach/detach filter, wiring |
| `android/app/src/main/res/xml/device_filter.xml` (modify) | Known ids (see Task 8) |

---

# Part 1: Settings (APK +12)

### Task 1: Setting specs, `AppSettings`, `SettingsStore`

**Files:**
- Create: `lib/settings/setting_spec.dart`, `lib/settings/app_settings.dart`, `lib/settings/settings_store.dart`
- Modify: `pubspec.yaml` (add `shared_preferences`)
- Test: `test/settings/settings_store_test.dart`

**Interfaces:**
- Produces:
  - `class SettingSpec<T> { final String key; final T defaultValue; final T? min, max; final List<T>? allowed; String? validate(T v); T clampOrDefault(Object? raw); }` (`validate` returns an error message or null).
  - `class AppSettings` with fields below (Durations as `Duration`), `static const AppSettings defaults`, `AppSettings copyWith({...})`.
  - `class SettingsStore extends ChangeNotifier { static Future<SettingsStore> load(); AppSettings get value; Future<void> update(AppSettings s); Future<void> resetGroup(SettingsGroup g); Future<void> resetAll(); }` and `enum SettingsGroup { connection, polling, linkTiming, logging, datalogImport, debug, defaults }`.

Proposed settings and ranges (**ranges confirmed by the user 2026-11-08**; default = today's value):

| Group | Key | Default | Range / allowed |
|---|---|---|---|
| connection | baud | 115200 | 1200…3 000 000 (list: 9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600 + custom) |
| connection | dataBits | 8 | 5, 6, 7, 8 |
| connection | parity | none | none, odd, even |
| connection | stopBits | 1 | 1, 2 |
| connection | dtr, rts | off, off | on/off |
| connection | autoConnectOnAttach | on | on/off |
| polling | pollInterval | 1 s | 200 ms…60 s |
| polling | reconnectDelays | 2, 5, 10, 30 s | 1…4 values, each 1…600 s |
| linkTiming | replyTimeout | 3 s | 500 ms…30 s |
| linkTiming | settleAfterTimeout | 1 s | 0…10 s |
| linkTiming | kickEnabled | on | on/off (default of the generic profile) |
| linkTiming | kickAfter | 500 ms | 100 ms…5 s |
| linkTiming | kickCommand | `GET devicePower` | must start with `GET `, 5…64 chars |
| linkTiming | kickCollect | 100 ms | 20 ms…2 s |
| linkTiming | kickSettle | 200 ms | 0…2 s |
| linkTiming | maxKicks | 20 | 1…100 |
| logging | staleAfter | 5 s | 1…300 s |
| datalogImport | attempts | 3 | 1…10 |
| datalogImport | clockValidFrom | 2020-01-01 UTC | 2000-01-01…today (date) |
| datalogImport | futureSlack | 1 day | 0…365 days |
| debug | logLength | 2000 lines | 100…20 000 |
| defaults | doseUnit | µSv/h | cpm, µSv/h, µGy/h |

- [ ] **Step 1: Write failing tests** in `test/settings/settings_store_test.dart` (use `SharedPreferences.setMockInitialValues`):
  - `defaults equal today's constants`: `AppSettings.defaults.replyTimeout == Duration(seconds: 3)`, `kickCommand == 'GET devicePower'`, `maxKicks == 20`, `clockValidFrom == 1577836800`, `reconnectDelays == [2,5,10,30] s`, `logLength == 2000`.
  - `save then load round-trips every field`.
  - `out of range value falls back to default for that key only` (store `replyTimeoutMs = 99999999` and `pollIntervalMs = 500`; load → reply timeout default, poll 500 ms). `wrong type` (a string where an int is expected) → same.
  - `kickCommand without GET prefix is rejected by validate`, `baud 0 is rejected`, `reconnectDelays empty or 5 values is rejected`.
  - `resetGroup(linkTiming)` restores only link-timing keys; `resetAll` restores all.
  - `update notifies listeners once`.
- [ ] **Step 2: Run** `flutter test test/settings` → FAIL (files missing).
- [ ] **Step 3: Implement** the three files per the Interfaces block. One `List<SettingSpec>` per group drives `validate`, `load` clamping and `reset`; keys are the camelCase names in the table with unit suffix (`replyTimeoutMs`).
- [ ] **Step 4: Run** `flutter test test/settings` → PASS; `flutter test` → all pass.
- [ ] **Step 5: Commit** `feat(settings): specs, AppSettings and SettingsStore`.

### Task 2: Feed settings into the existing classes

**Files:**
- Modify: `lib/device/radpro_client.dart`, `lib/device/device_service.dart`, `lib/datalog/datalog_importer.dart`, `lib/logging/log_recorder.dart`, `lib/debug/debug_log.dart`, `lib/device/serial_transport.dart`, `lib/main.dart`
- Test: existing tests, plus additions in `test/device/radpro_client_test.dart`, `test/device/device_service_test.dart`, `test/datalog/datalog_importer_test.dart`, `test/debug/debug_log_test.dart`

**Interfaces:**
- Consumes: `AppSettings` (Task 1).
- Produces:
  - `RadProClient(transport, {Duration inactivityTimeout, settleAfterTimeout, kickAfter, kickCollect, kickSettle, String kickCommand, bool kickEnabled = true, int maxKicks = 20})` (`maxKicks` moves from `static const` to a final field).
  - `DeviceService({required Opener opener, required AppSettings Function() settings})`; `pollInterval` and `reconnectDelays` read from `settings()` at each connect.
  - `DatalogImporter` takes `attempts`, `clockValidFrom`, `futureSlack`; `LogRecorder` takes `staleAfter` (already does); `DebugLog.capacity` settable at runtime (`set capacity(int)` trims at once).
  - `typedef Opener = Future<SerialTransport?> Function(AppSettings s)`.

- [ ] **Step 1: Write failing tests:** `kickEnabled false sends no kick after 5 s of silence (only a timeout)`; `maxKicks 2 stops after 2 kicks`; `DeviceService uses pollInterval from settings (fake_async: 200 ms → 5 polls in 1 s)`; `importer attempts 1 does not retry`; `importer honours clockValidFrom and futureSlack`; `DebugLog capacity change trims immediately`.
- [ ] **Step 2: Run** the named tests → FAIL.
- [ ] **Step 3: Implement.** Delete the top-level constants `clockValidFrom`, `clockFutureSlack`, `datalogAttempts` once nothing references them. `UsbSerialTransport.openFirst` reads baud/bits/parity/stop/DTR/RTS from `AppSettings` for now (replaced by profiles in Task 7). Existing tests keep passing by building `AppSettings.defaults`.
- [ ] **Step 4: Run** `flutter test && flutter analyze` → all pass, clean.
- [ ] **Step 5: Commit** `refactor: read fixed values from AppSettings`.

### Task 3: Settings screen + APK +12

**Files:**
- Create: `lib/ui/settings_screen.dart`
- Modify: `lib/ui/home_shell.dart` (gear `IconButton` before the bug icon, tooltip "Settings"), `lib/main.dart` (load `SettingsStore`, pass down), `pubspec.yaml` (`1.0.0+12`)
- Test: `test/ui/settings_screen_test.dart` (widget tests)

**Interfaces:**
- Consumes: `SettingsStore`, `SettingSpec.validate`.
- Produces: `class SettingsScreen extends StatelessWidget { SettingsScreen({required SettingsStore store}); }`.

- [ ] **Step 1: Write failing widget tests:** `shows one section per SettingsGroup`; `entering 99999999 in reply timeout shows the range message and does not save`; `kick command "SET x" shows error`; `Reset group restores defaults and notifies`; `banner text "Changes apply on the next connect" is visible`; `debug log length applies at once` (capacity changes without reconnect).
- [ ] **Step 2: Run** `flutter test test/ui/settings_screen_test.dart` → FAIL.
- [ ] **Step 3: Implement** the screen: `ListView` of `ExpansionTile`s per group, each row = label + help text + field (number field, dropdown or switch from the spec), validation on change, per-group and all reset buttons with confirm dialog. Reuse `theme.dart` tokens.
- [ ] **Step 4: Run** `flutter test && flutter analyze` → pass.
- [ ] **Step 5: Build** `flutter build apk --release --split-per-abi`; check `app-arm64-v8a-release.apk` < 30 MiB; send with SendUserFile (ToolSearch `select:SendUserFile`) with checklist: open Settings; change poll interval to 2 s, reconnect, confirm polls in debug log are 2 s apart; enter an invalid value; reset all; UT334A still connects and logs. **Stop and wait for the user's log.**
- [ ] **Step 6: Commit** `feat(settings): settings screen (APK +12)`; append ledger line; after the user's report, note result in `docs/notes.md`.

---

# Part 2: Device picker and profiles (APK +13)

### Task 4: `ConnectionProfile` and presets

**Files:**
- Create: `lib/device/connection_profile.dart`
- Test: `test/device/connection_profile_test.dart`

**Interfaces:**
- Consumes: `AppSettings` (generic values).
- Produces: `class ConnectionProfile { baud, dataBits, parity, stopBits, dtr, rts, kickEnabled, kickAfter, kickCommand; toJson/fromJson; copyWith }`, `ConnectionProfile presetFor({required int? vid, required int? pid, required AppSettings settings})`.

Preset rule (from the spec): CH340 (vid 0x1A86) → `kickEnabled = true`; CDC 0483:5740 → `kickEnabled = false`; anything else → generic = the Settings values. Baud and the rest come from Settings in all cases.

- [ ] **Step 1: Write failing tests:** `presetFor(0x1A86, 0x7523).kickEnabled == true`; `presetFor(0x0483, 0x5740).kickEnabled == false`; `presetFor(0x0403, 0x6001)` (FTDI) equals the generic values from Settings; `presetFor(null, null)` generic; `json round-trip`; `fromJson with baud 0 falls back to the generic baud`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** both. Vendor/product ids live as named constants in this file only.
- [ ] **Step 4: Run** `flutter test` → pass.
- [ ] **Step 5: Commit** `feat(device): connection profiles with USB-id presets`.

### Task 5: USB listing and `open(ref, profile)`

**Files:**
- Modify: `lib/device/serial_transport.dart`
- Test: `test/device/serial_transport_test.dart` (pure parts only; `UsbSerial` is not mockable)

**Interfaces:**
- Produces:
  - `class UsbDeviceRef { final int? vid, pid; final String? serial; final String name, product, manufacturer; String get key; bool matches(UsbDeviceRef other); }` where `key` = `vid:pid` hex plus `#serial` when present, and `matches` compares vid, pid and serial (not `name`).
  - `static Future<List<UsbDeviceRef>> UsbSerialTransport.list()`, `static Future<UsbSerialTransport?> UsbSerialTransport.open(UsbDeviceRef ref, ConnectionProfile p)`.
  - Mapping helpers `usbParity(Parity)`, `usbStopBits(int)`, `usbDataBits(int)`.

- [ ] **Step 1: Write failing tests:** `matches ignores device name`; `matches requires same serial when both have one`; `key formats 1a86:7523`; `parity/stop/data bits map to the UsbPort constants`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** `list()` keeps today's per-device debug lines; no VID filter. `open` logs VID:PID and the profile, applies DTR/RTS/params/flow-off as today. Remove `ch340Vid` and `openFirst`.
- [ ] **Step 4: Run** `flutter test` → pass (main.dart temporarily uses `list().first`; replaced in Task 7).
- [ ] **Step 5: Commit** `feat(usb): list any USB serial device, open with a profile`.

### Task 6: ERROR means absent

**Files:**
- Modify: `lib/device/device_service.dart`, `lib/ui/live_screen.dart:122`, `lib/ui/controls_screen.dart:262`
- Test: `test/device/device_service_test.dart`

**Interfaces:**
- Produces: `Set<String> DeviceService.unsupported` (names such as `tubeType`, `tubeSensitivity`, `deviceTimeZone`), cleared on disconnect. An `ERROR` reply to an initial GET adds the name; a timeout or closed link does not.

- [ ] **Step 1: Write failing tests:** `ERROR to GET tubeType adds tubeType to unsupported, no retry, link stays connected`; `timeout on GET tubeType does not add it`; `unsupported is cleared on disconnect`; widget test: `tube row hidden when tubeType unsupported`, `dose rows hidden when tubeSensitivity unsupported`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** In `_initialReads.step`, catch the `StateError('ERROR reply …')` path separately (log tag `INFO`, not `ERR`). The UI hides rows whose name is in `unsupported`. Polling GETs stay as they are (all five are required for a live reading; a device without them is out of scope: say so in `docs/notes.md`).
- [ ] **Step 4: Run** `flutter test && flutter analyze` → pass.
- [ ] **Step 5: Commit** `feat(device): hide fields the device answers ERROR to`.

### Task 7: `DeviceRegistry` (type, remembered device, profiles) and service wiring

**Files:**
- Create: `lib/device/device_registry.dart`
- Modify: `lib/device/device_service.dart`, `lib/main.dart`
- Test: `test/device/device_registry_test.dart`, additions in `test/device/device_service_test.dart`

**Interfaces:**
- Consumes: `UsbDeviceRef`, `ConnectionProfile`, `presetFor`, `SettingsStore`.
- Produces: `enum ConnectionType { usb, bluetooth }`; `class DeviceRegistry extends ChangeNotifier { static Future<DeviceRegistry> load(); ConnectionType get type; UsbDeviceRef? get remembered; Future<void> setType(ConnectionType); Future<void> remember(UsbDeviceRef, ConnectionProfile); Future<void> forget(); ConnectionProfile profileFor(UsbDeviceRef, AppSettings); Future<void> saveProfile(UsbDeviceRef, ConnectionProfile); }` — profiles keyed by `UsbDeviceRef.key`.
- `DeviceService.opener` becomes `Future<SerialTransport?> Function(AppSettings)`; the composition in `main.dart` is `registry.type == usb → list(), pick remembered (matches) else first serial device, open(ref, registry.profileFor(ref, s))`. `DeviceService.currentRef` exposes the open device for the UI.

- [ ] **Step 1: Write failing tests:** `type and remembered device persist across load`; `profileFor creates the preset on first use and returns the saved profile afterwards`; `forget clears remembered but keeps the stored profile`; `setType(bluetooth) persists`; opener selection: `remembered device present among two → that one opens` (inject a fake lister), `remembered absent → none opens when remembered is set (do not silently use another device)`, `nothing remembered → first device opens`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement.** The opener-selection logic is a pure function `UsbDeviceRef? chooseDevice(List<UsbDeviceRef> available, UsbDeviceRef? remembered)` in `device_registry.dart`, unit-tested directly. `RadProClient` is built from the profile's `kickEnabled/kickAfter/kickCommand`.
- [ ] **Step 4: Run** `flutter test && flutter analyze` → pass.
- [ ] **Step 5: Commit** `feat(device): registry of remembered device and profiles`.

### Task 8: Attach/detach filter and `device_filter.xml`

**Files:**
- Modify: `lib/main.dart`, `android/app/src/main/res/xml/device_filter.xml`
- Test: `test/device/attach_policy_test.dart` (pure function)

**Interfaces:**
- Produces: `AttachAction attachPolicy({required UsbEventKind kind, required UsbDeviceRef? eventDevice, required UsbDeviceRef? remembered, required bool autoConnect})` with `enum AttachAction { connect, disconnect, ignore }`.

Rules: attach → `connect` only if `autoConnect` and (nothing remembered, or the event device matches the remembered one); detach → `disconnect` only if it matches the device currently open (or nothing is open); everything else `ignore`.
`device_filter.xml` ids: `vendor-id="6790"` (1A86), `vendor-id="1155" product-id="22336"` (0483:5740), `vendor-id="1027"` (0403 FTDI), `vendor-id="4292"` (10C4 CP210x), `vendor-id="1659"` (067B PL2303); decimal as Android requires.

- [ ] **Step 1: Write failing tests** for `attachPolicy`: keyboard attach while a unit is remembered → ignore; remembered device attaches → connect; autoConnect off → ignore; detach of an unrelated device → ignore; detach of the open one → disconnect; nothing remembered + any serial device attaches → connect.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** `attachPolicy`, use it in the `usbEventStream` listener, update the XML (check the decimal values with a calculator before saving).
- [ ] **Step 4: Run** `flutter test && flutter analyze` → pass.
- [ ] **Step 5: Commit** `feat(usb): attach policy and device filter for all known serial chips`.

### Task 9: Picker sheet, profile editing, APK +13

**Files:**
- Create: `lib/ui/device_picker_sheet.dart`
- Modify: `lib/ui/home_shell.dart` (badge tap opens the sheet), `lib/ui/settings_screen.dart` (section "Device profiles": one tile per remembered profile, reusing the connection and kick fields, saved through `DeviceRegistry.saveProfile`), `pubspec.yaml` (`1.0.0+13`)
- Test: `test/ui/device_picker_sheet_test.dart`

**Interfaces:**
- Consumes: `DeviceRegistry`, `UsbSerialTransport.list`, `DeviceService`.
- Produces: `Future<void> showDevicePicker(BuildContext, {required DeviceRegistry registry, required DeviceService device, Future<List<UsbDeviceRef>> Function() lister = UsbSerialTransport.list})`.

Sheet content: segmented control **USB | Bluetooth** (saved via `setType`); USB lists name, manufacturer/product and `VID:PID`, a refresh button, the remembered device marked; tap → `remember` + `disconnect` + `connect`; **Forget** on the remembered one. Bluetooth choice shows "Coming in the next version". Empty list shows "No USB serial device found. Plug the unit in."; a lister that throws shows the error text, not a crash.

- [ ] **Step 1: Write failing widget tests:** `lists devices from the lister with VID:PID`; `tap remembers the device and connects`; `Forget clears the mark`; `Bluetooth segment shows the coming-soon text`; `empty list message`; `lister error is shown, sheet stays open`; `badge tap opens the sheet`.
- [ ] **Step 2: Run** → FAIL.
- [ ] **Step 3: Implement** the sheet and the Settings "Device profiles" section.
- [ ] **Step 4: Run** `flutter test && flutter analyze` → pass.
- [ ] **Step 5: Build** release split-per-abi; send the arm64 APK with checklist: (1) UT334A plugged in → app opens/connects, picker shows `1a86:7523` marked; (2) unplug and replug → reconnects to the same unit; (3) Forget, then pick again; (4) switch to Bluetooth and back; (5) with a hub or other USB device attached, the link is not dropped; (6) optional: looped FTDI shows in the list, opens, requests time out cleanly (TX in the log, echo dropped). **Stop and wait for the user's log.**
- [ ] **Step 6: Commit** `feat(devices): device picker and profiles (APK +13)`; ledger line; after the report, `docs/notes.md` entry.

### Task 10: Docs

**Files:** Modify `CLAUDE.md` (Next-session block: Parts 1–2 done, Part 3 Bluetooth next), `docs/notes.md`, `README.md` (supported devices table from the spec).

- [ ] **Step 1:** Update the three files, keeping `CLAUDE.md` small (rule 3).
- [ ] **Step 2: Commit** `docs: multi-device support done, Bluetooth next`.

---

## Self-review

- **Spec coverage:** Part 1 groups → Tasks 1–3 (Connection, Polling, Link timing, Logging, Datalog import, Debug, Defaults all in the Task 1 table); reset per group/all, next-connect note, debug-log-at-once → Task 3; picker/type persisted/remembered/Forget/auto-connect → Tasks 7–9; profiles by USB id and editable → Tasks 4, 7, 9; ERROR-means-absent → Task 6; `device_filter.xml` → Task 8; no-USB-host handling → Task 9 (lister error/empty text; `uses-feature` already `required=false`); other-phone constraints → Global Constraints; Bluetooth placeholder → Task 9; `radpro_sim.py` is Part 3 (not here).
- **Open:** execution method (Native recommended, user has not chosen yet: ask at the start of the new session).
- **Type names consistent:** `AppSettings`, `SettingsStore`, `ConnectionProfile`, `UsbDeviceRef`, `DeviceRegistry`, `Opener`, `attachPolicy`, `unsupported` are used identically across tasks.
