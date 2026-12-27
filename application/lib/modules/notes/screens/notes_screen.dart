import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_strings.dart';
import '../../../services/call_socket_service.dart';
import '../../../services/network_exceptions.dart';
import '../../call/providers/call_provider.dart';
import '../models/note.dart';
import '../providers/notes_provider.dart';

class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});

  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  List<Note>? _notes;
  String? _problem;
  StreamSubscription<CallSocketEvent>? _events;

  @override
  void initState() {
    super.initState();
    // A note can arrive while the list is open
    _events = ref.read(callSocketProvider).events.listen((event) {
      if (event is NoteReceived) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _events?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final notes = await ref.read(notesProvider).load();
      if (mounted) {
        setState(() {
          _notes = notes;
          _problem = null;
        });
      }
    } on NetworkException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = _notes;
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.callNotes)),
      body: notes == null && _problem == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (_problem != null) Text(_problem!),
                  if (notes != null && notes.isEmpty)
                    const Text(
                      'No notes yet. When your assistant takes a call, '
                      'its notes appear here.',
                    ),
                  for (final note in notes ?? <Note>[]) _NoteCard(note),
                ],
              ),
            ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard(this.note);

  final Note note;

  String _time(BuildContext context) {
    final format = MaterialLocalizations.of(context);
    final day = format.formatMediumDate(note.createdAt);
    final time = format.formatTimeOfDay(TimeOfDay.fromDateTime(note.createdAt));
    return '$day, $time';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Card(
      child: ExpansionTile(
        title: Text(note.callerName),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_time(context), style: text.bodySmall),
            if (note.urgency == 'high')
              Text('Urgent', style: TextStyle(color: colors.error)),
            const SizedBox(height: 4),
            Text(note.summary),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (note.reason.isNotEmpty) Text('Reason: ${note.reason}'),
          if (note.callbackTime.isNotEmpty)
            Text('Call back: ${note.callbackTime}'),
          if (note.actionItems.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('To do', style: text.titleSmall),
            for (final item in note.actionItems) Text('• $item'),
          ],
          if (note.transcript.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Conversation', style: text.titleSmall),
            for (final line in note.transcript)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${line.speaker == 'caller' ? note.callerName : 'Assistant'}: '
                  '${line.text}',
                ),
              ),
          ],
        ],
      ),
    );
  }
}
