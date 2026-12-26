import 'package:material_ui/material_ui.dart';

import '../api.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.api});

  final Api api;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const _languageNames = {'hi-IN': 'Hindi', 'en-IN': 'English'};

  final _name = TextEditingController();
  final _status = TextEditingController();
  final _instructions = TextEditingController();
  final Set<String> _languages = {};
  bool _enabled = true;
  String _tone = 'friendly';
  double _ringSeconds = 25;
  bool _loaded = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _status.dispose();
    _instructions.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final s = await widget.api.settings();
      if (!mounted) return;
      setState(() {
        _name.text = s['assistantName'] as String;
        _status.text = s['status'] as String;
        _instructions.text = s['instructions'] as String;
        _enabled = s['enabled'] as bool;
        _tone = s['tone'] as String;
        _ringSeconds = (s['answerAfterSeconds'] as num).toDouble();
        _languages.addAll((s['languages'] as List<dynamic>).cast<String>());
        _loaded = true;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.saveSettings({
        'enabled': _enabled,
        'assistantName': _name.text.trim(),
        'status': _status.text.trim(),
        'instructions': _instructions.text.trim(),
        'tone': _tone,
        'answerAfterSeconds': _ringSeconds.round(),
        'languages': _languages.toList(),
      });
      messenger.showSnackBar(const SnackBar(content: Text('Saved')));
    } on ApiException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Assistant settings')),
      body: !_loaded
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!),
                        TextButton(
                          onPressed: _load,
                          child: const Text('Try again'),
                        ),
                      ],
                    ),
            )
          : ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Text(
                  'The assistant does not answer calls yet. '
                  'It will use these settings once added.',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Answer when I cannot'),
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
                TextField(
                  controller: _name,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Assistant name',
                  ),
                ),
                TextField(
                  controller: _status,
                  maxLength: 200,
                  decoration: const InputDecoration(
                    labelText: 'My status (e.g. in a meeting until 4)',
                  ),
                ),
                TextField(
                  controller: _instructions,
                  maxLength: 2000,
                  maxLines: 4,
                  minLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Instructions for the assistant',
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: _tone,
                  decoration: const InputDecoration(labelText: 'Tone'),
                  items: [
                    for (final tone in ['friendly', 'formal', 'brief'])
                      DropdownMenuItem(value: tone, child: Text(tone)),
                  ],
                  onChanged: (v) => _tone = v!,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in _languageNames.entries)
                      FilterChip(
                        label: Text(entry.value),
                        selected: _languages.contains(entry.key),
                        onSelected: (on) => setState(() {
                          if (on) {
                            _languages.add(entry.key);
                          } else if (_languages.length > 1) {
                            _languages.remove(entry.key);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Ring for ${_ringSeconds.round()} seconds'),
                Slider(
                  value: _ringSeconds,
                  min: 10,
                  max: 60,
                  divisions: 50,
                  onChanged: (v) => setState(() => _ringSeconds = v),
                ),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: const Text('Save'),
                ),
              ],
            ),
    );
  }
}
