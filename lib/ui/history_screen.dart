import 'package:flutter/material.dart';

import '../data/app_database.dart';
import '../debug/debug_log.dart';
import '../logging/log_recorder.dart';
import '../model/models.dart';
import 'format.dart';
import 'session_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.db, required this.recorder});

  final AppDatabase db;
  final LogRecorder recorder;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<Session>? _sessions;
  bool _wasRecording = false;

  @override
  void initState() {
    super.initState();
    widget.recorder.addListener(_onRecorder);
    _reload();
  }

  @override
  void dispose() {
    widget.recorder.removeListener(_onRecorder);
    super.dispose();
  }

  void _onRecorder() {
    // reload when a session starts or stops (not on every reading)
    if (widget.recorder.recording != _wasRecording) _reload();
  }

  Future<void> _reload() async {
    _wasRecording = widget.recorder.recording;
    final s = await widget.db.sessions();
    if (mounted) setState(() => _sessions = s);
  }

  Future<bool> _confirmDelete(Session s) async {
    if (widget.recorder.recording && widget.recorder.sessionId == s.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stop the log before deleting this session'),
        ),
      );
      return false;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete session?'),
        content: Text(
          'Session of ${fmtDateTime(s.startedAt)} and all its readings '
          'will be deleted from the phone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final list = _sessions;
    if (list == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _reload,
      child: list.isEmpty
          ? ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      'No sessions yet. Start a log on the Live tab.',
                    ),
                  ),
                ),
              ],
            )
          : ListView.builder(
              itemCount: list.length,
              itemBuilder: (context, i) {
                final s = list[i];
                final live =
                    widget.recorder.recording &&
                    widget.recorder.sessionId == s.id;
                final dur = s.endedAt != null
                    ? fmtDuration(
                        Duration(milliseconds: s.endedAt! - s.startedAt),
                      )
                    : (live ? 'recording' : 'open');
                return Dismissible(
                  key: ValueKey(s.id),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    color: Theme.of(context).colorScheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(Icons.delete_outline),
                  ),
                  confirmDismiss: (_) => _confirmDelete(s),
                  onDismissed: (_) async {
                    await widget.db.deleteSession(s.id!);
                    debugLog.add('HIST', 'deleted session ${s.id}');
                    setState(() => list.removeAt(i));
                  },
                  child: ListTile(
                    leading: Icon(
                      s.source == 'device'
                          ? Icons.memory_outlined
                          : Icons.phone_android_outlined,
                    ),
                    title: Text(fmtDateTime(s.startedAt)),
                    subtitle: Text(
                      '$dur · ${s.source} · '
                      '${s.doseUnit == DoseUnit.cpm ? 'cpm only' : s.doseUnit.label}',
                    ),
                    trailing: s.clockSuspect
                        ? const Tooltip(
                            message:
                                'Unit clock was not set (time before 2020)',
                            child: Icon(Icons.warning_amber_outlined),
                          )
                        : null,
                    onTap: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SessionScreen(db: widget.db, session: s),
                        ),
                      );
                      _reload();
                    },
                  ),
                );
              },
            ),
    );
  }
}
