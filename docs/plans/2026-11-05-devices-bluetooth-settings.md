# Rad Pro Link: other devices, Bluetooth, settings (plan draft, 2026-11-05)

Status: **approved 2026-11-05** (user answers below). Build starts in a new session; turn this into a
task-by-task plan first (superpowers:writing-plans), then build part by part, one APK per part.

## User decisions (2026-11-05)
1. **Picker = connection type first, then the device.** The user picks **USB or Bluetooth**; the choice is
   **persisted**. In USB the app lists the available USB serial devices, in Bluetooth the available (paired)
   Bluetooth devices. The chosen device is remembered too.
2. Facts (command names, 2³² limits, ms per minute, chart tick steps, text formats) stay in code. **The app must
   also work on other phones**, not only the test phone: no phone-specific assumptions (see "Other phones").
3. Test hardware: an **FTDI with TX looped to RX**, an **HC-05 with TX looped to RX**, or either connected to the PC.
4. Order: **Settings → Picker → Bluetooth**, one APK per part.
5. `shared_preferences` approved for storing settings.
Request (user, 2026-11-05): work with other Rad Pro devices (and future ones), maybe via a list picker;
Bluetooth serial in case HC-05 modules get added to a unit; an app settings screen, with **no hardcoded
values** in the app.

## What exists today (read from the code)

- `UsbSerialTransport.openFirst()` opens the **first CH340** (`vid 0x1A86`), always 115200 8N1, DTR/RTS off.
- `main.dart` drops USB attach/detach events that are not from a CH340; `device_filter.xml` lists only 6790.
- `RadProClient` always runs the CH340 "kick" (needed for CH340 only: no zero-length packet).
- Fixed values: poll 1 s; reconnect 2/5/10/30 s; reply timeout 3 s; settle 1 s; kick after 500 ms, kick
  `GET devicePower`, collect 100 ms, settle 200 ms, 20 kicks max; stale reading 5 s; datalog 3 attempts;
  clock-valid-from 2020-01-01; future slack 1 day; debug log 2000 lines.

## What other Rad Pro devices use (read from the Rad Pro source, 2026-11-05)

| Device | Link to the phone | USB id |
|---|---|---|
| UNI-T UT334A (this fork) | CH340G inside | 1A86:7523 (PID seen in the log) |
| GQ GMC-800 (v1) | CH340 (per its install guide) | 1A86:7523 |
| GQ GMC-800 v2, FNIRSI GC-01 / GC-03, Bosean FS-600 / FS-1000 / FS-5000 | MCU's own USB serial (CDC) | 0483:5740 (`stm32_comm.c`) |
| FS2011 | user-added USB-serial adapter (FTDI or other) | depends on the adapter |

Every device speaks the same text protocol. The `usb_serial` library already has CDC, CH34x, FTDI, CP210x and
PL2303 drivers, so the main change is removing the CH340-only filter.

## Proposed design

### Part 1: Settings (first, because parts 2 and 3 read from it)
- A **Settings** screen (gear icon in the app bar). Stored on the phone (`shared_preferences`, new package).
- Every current fixed value from the list above becomes a setting, with today's value as the default, a short
  explanation, input checks (range), and **Reset to defaults** (per group and all).
- Groups: *Connection* (baud, data bits, parity, stop bits, DTR, RTS, auto-connect on plug-in),
  *Polling* (interval, reconnect delays), *Link timing* (reply timeout, settle, kick on/off, kick delay,
  kick command, collect, kick settle, max kicks), *Logging* (stale after), *Datalog import* (attempts,
  clock-valid-from date, future slack), *Debug* (log length), *Defaults* (dose unit preselected at session start).
- Changes apply on the next connect (the screen says so); debug log length applies at once.
- **Proposal (user decides):** values that are facts, not choices, stay in code: protocol command
  names, uint32 limits (2³²), ms per minute, chart tick steps, text formats.

### Part 2: Device picker and device profiles
- **Picker (user decision 1):** a "Devices" sheet (opened from the connection badge). Top: a **USB / Bluetooth**
  choice, saved. Below it, the device list for that type: USB lists every USB serial device the phone sees
  (name, maker, VID:PID); Bluetooth (after part 3) lists paired devices. Tapping one connects; the app
  remembers it and auto-connects to it next time. "Forget" removes it. In part 2 the Bluetooth choice
  shows "coming in the next version" (my call; placement of the sheet is my call too).
- **Profiles:** each remembered device keeps its own connection settings (baud, kick on/off, etc.),
  starting from a profile matched by USB id: CH340 → kick on; CDC 0483:5740 → kick off; anything else →
  generic defaults. The user can edit any profile in Settings.
- **Future devices:** the app identifies the unit from `GET deviceId` (`hardware;software;id`) and shows it,
  but behaviour does not depend on a model list. Optional commands are found by asking: if `GET tubeType` (or
  any other) returns `ERROR`, that field is hidden instead of failing. No device names in code.
- `device_filter.xml` (auto-open the app on plug-in) gets the known ids: 1A86 (CH340), 0483:5740 (Rad Pro CDC),
  0403 (FTDI), 10C4 (CP210x), 067B (PL2303). Android reads this file at install time, so it cannot be a
  setting; other devices still work, but only from the picker.

### Part 3: Bluetooth serial (HC-05, classic SPP)
- A `BluetoothSerialTransport` behind the existing `SerialTransport` interface, so client, poller, logging
  and import work unchanged.
- Implementation (my recommendation): a small Kotlin RFCOMM channel in `MainActivity` (SPP UUID
  00001101-…), instead of an old Flutter Bluetooth package (most are unmaintained; `usb_serial` already
  needed patching for AGP 9).
- Pairing happens in Android's Bluetooth settings (PIN 1234 by default on HC-05); the picker lists paired
  devices. Permission: `BLUETOOTH_CONNECT` (Android 12+), asked when first opening the Bluetooth list.
- Link loss = like unplug: disconnect, then the existing reconnect series (no cable event exists for Bluetooth).
- Baud rate is set on the HC-05 itself (AT commands), not by the phone; Rad Pro needs 115200 on the module.
- Note: HC-05 on the UT334A was dropped on 2026-11-01 (false counts). This part is app-only; any hardware
  or firmware change stays a separate decision.

### Other phones (user decision 2)
- No assumptions tied to the test phone: no fixed screen sizes, no Samsung-only behaviour, no single ABI.
- Release builds keep all ABIs (`--split-per-abi` gives arm64-v8a, armeabi-v7a, x86_64); only the *test* APK
  sent here is arm64.
- Bluetooth permissions for every Android version the app's minSdk allows: `BLUETOOTH_CONNECT` on Android 12+;
  `BLUETOOTH` (maxSdkVersion 30) below. Listing paired devices needs no scan, so no location permission
  (to check while building).
- Phones without USB host or without Bluetooth: the picker shows the type as unavailable instead of failing
  (`uses-feature` stays `required="false"`; add the same for Bluetooth).

### Testing
- Unit tests for settings (defaults, ranges, reset, persistence), picker/profile choice, ERROR-means-absent,
  and the Bluetooth transport over the fake transport. Existing tests (125) must still pass.
- APK tests on the test phone (+12 onwards), one per part: release arm64, debug log with Copy.
- Real links (user decision 3):
  - **Looped FTDI / looped HC-05:** the app receives its own request back (`GET tubeRate`), which is not an
    `OK`/`ERROR` line, so the framer drops it and requests time out. This checks open, detect, write/read
    bytes and unplug/link loss only (the debug log shows TX and the dropped echo), not a working session.
  - **FTDI or HC-05 on the PC:** a working session needs the PC to answer like Rad Pro. Proposal (my call,
    to confirm when building): a small PC script `tools/radpro_sim.py` (pyserial) that answers
    the commands the app sends with fixed sample values. Stays inside this repo (rule 5).
  - CH340 on the UT334A stays the regression test for every part.
- No other Rad Pro device is available: CDC (0483:5740) support is tested in unit tests and by FTDI only.

## Still open (ask while building)
- Exact settings ranges (min/max per value): proposed in the task plan, shown to the user before coding.
- Whether `radpro_sim.py` is wanted, or the user prefers a PC terminal for replies.
