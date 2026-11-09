import 'package:flutter/material.dart';

import '../debug/debug_log.dart';
import '../model/models.dart';
import '../settings/app_settings.dart';
import '../settings/setting_spec.dart';
import '../settings/settings_store.dart';
import 'theme.dart';

const _savedNextConnect = 'Saved. Applies on the next connect';
const _savedNow = 'Saved. Applied now';

/// Settings main page: one row per group; each opens its own page.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.store});

  final SettingsStore store;

  static IconData iconOf(SettingsGroup g) => switch (g) {
        SettingsGroup.connection => Icons.usb,
        SettingsGroup.polling => Icons.timer_outlined,
        SettingsGroup.linkTiming => Icons.swap_horiz,
        SettingsGroup.logging => Icons.fiber_manual_record_outlined,
        SettingsGroup.datalogImport => Icons.download_outlined,
        SettingsGroup.debug => Icons.bug_report_outlined,
        SettingsGroup.defaults => Icons.tune,
      };

  static String summaryOf(SettingsGroup g, AppSettings s) => switch (g) {
        SettingsGroup.connection =>
          '${s.baud} ${s.dataBits}${s.parity.name[0].toUpperCase()}'
              '${s.stopBits} · '
              '${s.autoConnectOnAttach ? 'connect on attach' : 'manual connect'}',
        SettingsGroup.polling =>
          'Every ${s.pollInterval.inMilliseconds} ms',
        SettingsGroup.linkTiming =>
          'Timeout ${s.replyTimeout.inMilliseconds} ms · '
              'kick ${s.kickEnabled ? 'on' : 'off'}',
        SettingsGroup.logging => 'Stale after ${s.staleAfter.inSeconds} s',
        SettingsGroup.datalogImport =>
          '${s.datalogAttempts} attempts · clock valid from '
              '${_date(s.clockValidFrom)}',
        SettingsGroup.debug => '${s.logLength} lines',
        SettingsGroup.defaults => 'Dose unit ${s.doseUnit.label}',
      };

  Future<void> _resetAll(BuildContext context) async {
    if (!await _confirm(context, 'Reset all settings to defaults?', 'Reset all')) {
      return;
    }
    await store.resetAll();
    debugLog.capacity = store.value.logLength;
    if (context.mounted) {
      showMessage(ScaffoldMessenger.of(context), 'All settings reset');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          PopupMenuButton<void>(
            tooltip: 'More',
            itemBuilder: (_) => [
              PopupMenuItem<void>(
                onTap: () => _resetAll(context),
                child: const Text('Reset all settings'),
              ),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: messageRoom),
          children: [
            ListTile(
              leading: Icon(Icons.info_outline, color: scheme.primary),
              title: const Text('Changes apply on the next connect'),
              subtitle: const Text('The debug log length applies at once.'),
            ),
            const Divider(height: 1),
            for (final g in SettingsGroup.values)
              ListTile(
                leading: Icon(iconOf(g)),
                title: Text(g.label),
                subtitle: Text(summaryOf(g, store.value)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _GroupPage(group: g, store: store),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _date(int unixSeconds) {
  final d = DateTime.fromMillisecondsSinceEpoch(unixSeconds * 1000, isUtc: true);
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

Future<bool> _confirm(BuildContext context, String title, String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Display text of one stored value.
String _show(SettingSpec<dynamic> spec, Object v) {
  if (spec.key == 'clockValidFromS') return _date(v as int);
  if (spec.key == 'doseUnit') return DoseUnit.values.byName(v as String).label;
  if (spec.key == 'parity') {
    final s = v as String;
    return s[0].toUpperCase() + s.substring(1);
  }
  final text = v is List ? v.join(', ') : '$v';
  return spec.unit.isEmpty ? text : '$text ${spec.unit}';
}

class _GroupPage extends StatelessWidget {
  const _GroupPage({required this.group, required this.store});

  final SettingsGroup group;
  final SettingsStore store;

  Future<void> _save(BuildContext context, SettingSpec<dynamic> spec, Object v) async {
    await store.update(store.value.withValue(spec.key, v));
    final now = spec.key == 'logLength';
    if (now) debugLog.capacity = v as int;
    if (context.mounted) {
      showMessage(
        ScaffoldMessenger.of(context),
        now ? _savedNow : _savedNextConnect,
      );
    }
  }

  Future<void> _edit(BuildContext context, SettingSpec<dynamic> spec) async {
    final cur = store.value.valueOf(spec.key);
    Object? picked;
    if (spec.key == 'clockValidFromS') {
      final d = await showDatePicker(
        context: context,
        initialDate:
            DateTime.fromMillisecondsSinceEpoch((cur as int) * 1000, isUtc: true),
        firstDate: DateTime.utc(2000),
        lastDate: DateTime.now(),
        helpText: spec.label,
      );
      if (d != null) {
        picked = DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 1000;
      }
    } else if (spec.allowed != null) {
      picked = await showDialog<Object>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: Text(spec.label),
          children: [
            for (final a in spec.allowed!)
              ListTile(
                leading: Icon(
                  a == cur ? Icons.radio_button_checked : Icons.radio_button_off,
                ),
                title: Text(_show(spec, a as Object)),
                onTap: () => Navigator.of(ctx).pop(a),
              ),
          ],
        ),
      );
    } else {
      picked = await showDialog<Object>(
        context: context,
        builder: (_) => _EditDialog(spec: spec, current: cur),
      );
    }
    if (picked != null && context.mounted) await _save(context, spec, picked);
  }

  Future<void> _reset(BuildContext context) async {
    if (!await _confirm(context, 'Reset ${group.label} to defaults?', 'Reset')) {
      return;
    }
    await store.resetGroup(group);
    if (group == SettingsGroup.debug) debugLog.capacity = store.value.logLength;
    if (context.mounted) {
      showMessage(ScaffoldMessenger.of(context), '${group.label} reset');
    }
  }

  @override
  Widget build(BuildContext context) {
    final specs = appSettingSpecs.where((s) => s.group == group).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(group.label),
        actions: [
          PopupMenuButton<void>(
            tooltip: 'More',
            itemBuilder: (_) => [
              PopupMenuItem<void>(
                onTap: () => _reset(context),
                child: Text('Reset ${group.label}'),
              ),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: messageRoom),
          children: [
            for (final spec in specs)
              if (store.value.valueOf(spec.key) case final bool on)
                SwitchListTile(
                  title: Text(spec.label),
                  subtitle: Text(spec.help),
                  value: on,
                  onChanged: (v) => _save(context, spec, v),
                )
              else
                ListTile(
                  title: Text(spec.label),
                  subtitle: Text(_show(spec, store.value.valueOf(spec.key))),
                  trailing: const Icon(Icons.edit_outlined, size: 20),
                  onTap: () => _edit(context, spec),
                ),
          ],
        ),
      ),
    );
  }
}

/// Text entry for one value: shows help and range, Save only when valid.
class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.spec, required this.current});

  final SettingSpec<dynamic> spec;
  final Object current;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final TextEditingController _text;
  Object? _value;
  String? _error;

  SettingSpec<dynamic> get spec => widget.spec;

  @override
  void initState() {
    super.initState();
    final v = widget.current;
    _text = TextEditingController(text: v is List ? v.join(', ') : '$v');
    _value = v;
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String raw) {
    final cur = widget.current;
    final Object? parsed = switch (cur) {
      int _ => int.tryParse(raw.trim()),
      List _ => spec.parse?.call(raw),
      _ => raw,
    };
    setState(() {
      _value = parsed;
      _error = parsed == null
          ? (cur is int
              ? 'Enter a whole number'
              : 'Enter whole numbers separated by commas')
          : spec.validate(parsed);
    });
  }

  String get _range {
    final u = spec.unit.isEmpty ? '' : ' ${spec.unit}';
    if (spec.min != null && spec.max != null) {
      return 'Range ${spec.min} to ${spec.max}$u';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final valid = _error == null && _value != null;
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      title: Text(spec.label),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(spec.help, style: text.bodyMedium),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('edit-field'),
            controller: _text,
            autofocus: true,
            keyboardType: widget.current is String
                ? TextInputType.text
                : TextInputType.number,
            decoration: InputDecoration(
              suffixText: spec.unit.isEmpty ? null : spec.unit,
              helperText: _range.isEmpty ? null : _range,
              errorText: _error,
              errorMaxLines: 2,
            ),
            onChanged: _onChanged,
            onSubmitted: (_) {
              if (valid) Navigator.of(context).pop(_value);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: valid ? () => Navigator.of(context).pop(_value) : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
