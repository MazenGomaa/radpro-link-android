import 'package:flutter/material.dart';

import '../debug/debug_log.dart';
import '../settings/app_settings.dart';
import '../settings/setting_spec.dart';
import '../settings/settings_store.dart';

/// Every adjustable value, grouped. A value is saved as soon as it is valid;
/// an invalid one shows its message and is not saved.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});

  final SettingsStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// Bumped on reset so the fields rebuild with the restored values.
  int _epoch = 0;

  Future<bool> _confirm(String title, String action) async {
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

  Future<void> _resetGroup(SettingsGroup g) async {
    if (!await _confirm('Reset ${g.label} to defaults?', 'Reset')) return;
    await widget.store.resetGroup(g);
    if (g == SettingsGroup.debug) {
      debugLog.capacity = widget.store.value.logLength;
    }
    if (mounted) setState(() => _epoch++);
  }

  Future<void> _resetAll() async {
    if (!await _confirm('Reset all settings to defaults?', 'Reset all')) return;
    await widget.store.resetAll();
    debugLog.capacity = widget.store.value.logLength;
    if (mounted) setState(() => _epoch++);
  }

  @override
  Widget build(BuildContext context) {
    final specs = appSettingSpecs;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
        actions: [
          TextButton(onPressed: _resetAll, child: const Text('Reset all')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Container(
            color: scheme.secondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              'Changes apply on the next connect',
              style: TextStyle(color: scheme.onSecondaryContainer),
            ),
          ),
          for (final g in SettingsGroup.values)
            ExpansionTile(
              key: ValueKey('group-${g.name}'),
              title: Text(g.label),
              childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final s in specs.where((s) => s.group == g))
                  _SettingRow(
                    key: ValueKey('$_epoch-${s.key}'),
                    spec: s,
                    store: widget.store,
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _resetGroup(g),
                    child: Text('Reset ${g.label}'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatefulWidget {
  const _SettingRow({super.key, required this.spec, required this.store});

  final SettingSpec<dynamic> spec;
  final SettingsStore store;

  @override
  State<_SettingRow> createState() => _SettingRowState();
}

class _SettingRowState extends State<_SettingRow> {
  late final TextEditingController _text;
  String? _error;

  SettingSpec<dynamic> get spec => widget.spec;
  Object get _current => widget.store.value.valueOf(spec.key);

  @override
  void initState() {
    super.initState();
    final v = _current;
    _text = TextEditingController(text: v is List ? v.join(', ') : '$v');
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(Object v) async {
    await widget.store.update(widget.store.value.withValue(spec.key, v));
    if (spec.key == 'logLength') debugLog.capacity = v as int;
  }

  void _onText(String raw) {
    final Object? parsed = switch (_current) {
      int _ => int.tryParse(raw.trim()),
      List _ => spec.parse?.call(raw),
      _ => raw,
    };
    String? err;
    if (parsed == null) {
      err = _current is int
          ? 'Enter a whole number'
          : 'Enter comma separated whole numbers';
    } else {
      err = spec.validate(parsed);
    }
    setState(() => _error = err);
    if (err == null) _save(parsed!);
  }

  @override
  Widget build(BuildContext context) {
    final cur = _current;
    final theme = Theme.of(context);
    final Widget control;
    if (cur is bool) {
      control = SwitchListTile(
        key: ValueKey(spec.key),
        contentPadding: EdgeInsets.zero,
        title: Text(spec.label),
        subtitle: Text(spec.help),
        value: cur,
        onChanged: (v) async {
          await _save(v);
          if (mounted) setState(() {});
        },
      );
    } else if (spec.allowed != null) {
      control = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(spec.label, style: theme.textTheme.titleSmall),
          Text(spec.help, style: theme.textTheme.bodySmall),
          DropdownButton<Object>(
            key: ValueKey(spec.key),
            value: cur,
            isExpanded: true,
            items: [
              for (final a in spec.allowed!)
                DropdownMenuItem<Object>(value: a as Object, child: Text('$a')),
            ],
            onChanged: (v) async {
              if (v == null) return;
              await _save(v);
              if (mounted) setState(() {});
            },
          ),
        ],
      );
    } else {
      control = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(spec.label, style: theme.textTheme.titleSmall),
          Text(spec.help, style: theme.textTheme.bodySmall),
          TextField(
            key: ValueKey(spec.key),
            controller: _text,
            keyboardType: cur is String
                ? TextInputType.text
                : TextInputType.number,
            decoration: InputDecoration(
              suffixText: spec.unit.isEmpty ? null : spec.unit,
              errorText: _error,
              errorMaxLines: 2,
            ),
            onChanged: _onText,
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: control,
    );
  }
}
