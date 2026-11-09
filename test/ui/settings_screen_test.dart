import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:radprolink/debug/debug_log.dart';
import 'package:radprolink/settings/app_settings.dart';
import 'package:radprolink/settings/settings_store.dart';
import 'package:radprolink/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<SettingsStore> pumpScreen(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final store = await SettingsStore.load();
  tester.view.physicalSize = const Size(900, 8000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(home: SettingsScreen(store: store)),
  );
  return store;
}

Future<void> open(WidgetTester tester, SettingsGroup g) async {
  await tester.tap(find.text(g.label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows one section per SettingsGroup', (tester) async {
    await pumpScreen(tester);
    for (final g in SettingsGroup.values) {
      expect(find.text(g.label), findsOneWidget);
    }
  });

  testWidgets('banner says changes apply on the next connect', (tester) async {
    await pumpScreen(tester);
    expect(find.text('Changes apply on the next connect'), findsOneWidget);
  });

  testWidgets('99999999 in reply timeout shows the range message, not saved',
      (tester) async {
    final store = await pumpScreen(tester);
    await open(tester, SettingsGroup.linkTiming);
    await tester.enterText(
        find.byKey(const ValueKey('replyTimeoutMs')), '99999999');
    await tester.pump();
    expect(find.text('Enter a value from 500 to 30000 ms'), findsOneWidget);
    expect(store.value.replyTimeout, AppSettings.defaults.replyTimeout);
  });

  testWidgets('kick command "SET x" shows error and is not saved',
      (tester) async {
    final store = await pumpScreen(tester);
    await open(tester, SettingsGroup.linkTiming);
    await tester.enterText(
        find.byKey(const ValueKey('kickCommand')), 'SET x');
    await tester.pump();
    expect(find.text('Must start with "GET "'), findsOneWidget);
    expect(store.value.kickCommand, 'GET devicePower');
  });

  testWidgets('valid value is saved at once', (tester) async {
    final store = await pumpScreen(tester);
    await open(tester, SettingsGroup.polling);
    await tester.enterText(
        find.byKey(const ValueKey('pollIntervalMs')), '2000');
    await tester.pump();
    expect(store.value.pollInterval, const Duration(seconds: 2));
  });

  testWidgets('Reset group restores defaults and notifies', (tester) async {
    final store = await pumpScreen(tester);
    await open(tester, SettingsGroup.polling);
    await tester.enterText(
        find.byKey(const ValueKey('pollIntervalMs')), '2000');
    await tester.pump();
    var n = 0;
    store.addListener(() => n++);
    await tester.tap(find.text('Reset Polling'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(store.value.pollInterval, AppSettings.defaults.pollInterval);
    expect(n, 1);
    final field = tester.widget<TextField>(
        find.byKey(const ValueKey('pollIntervalMs')));
    expect(field.controller!.text, '1000');
  });

  testWidgets('debug log length applies at once', (tester) async {
    await pumpScreen(tester);
    addTearDown(() => debugLog.capacity = 2000);
    await open(tester, SettingsGroup.debug);
    await tester.enterText(find.byKey(const ValueKey('logLength')), '150');
    await tester.pump();
    expect(debugLog.capacity, 150);
  });
}
