import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_defaults.dart';
import '../../../constants/app_strings.dart';
import '../../../services/network_exceptions.dart';
import '../../../utils/snackbar_util.dart';
import '../../../utils/theme/palette.dart';
import '../../../utils/theme/theme_provider.dart';
import '../providers/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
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
      final s = await ref.read(settingsProvider).load();
      if (!mounted) return;
      setState(() {
        _name.text = s.assistantName;
        _status.text = s.status;
        _instructions.text = s.instructions;
        _enabled = s.enabled;
        _tone = s.tone;
        _ringSeconds = s.answerAfterSeconds.toDouble();
        _languages.addAll(s.languages);
        _loaded = true;
      });
    } on NetworkException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(settingsProvider).save({
        'enabled': _enabled,
        'assistantName': _name.text.trim(),
        'status': _status.text.trim(),
        'instructions': _instructions.text.trim(),
        'tone': _tone,
        'answerAfterSeconds': _ringSeconds.round(),
        'languages': _languages.toList(),
      });
      SnackbarUtil.showSuccess(AppStrings.assistantSettings, AppStrings.saved);
    } on NetworkException catch (e) {
      SnackbarUtil.showError(AppStrings.assistantSettings, e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text(AppStrings.assistantSettings)),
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
                  'The assistant answers when you decline a call or do not '
                  'pick up in time. Its notes appear under Call notes.',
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
                    for (final tone in tones)
                      DropdownMenuItem(value: tone, child: Text(tone)),
                  ],
                  onChanged: (v) => _tone = v!,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final entry in languageNames.entries)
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
                  child: const Text(AppStrings.save),
                ),
                const SizedBox(height: 24),
                const Text('App theme'),
                const SizedBox(height: 8),
                // Applied at once and kept on this phone
                SegmentedButton<AppThemeChoice>(
                  segments: [
                    for (final choice in AppThemeChoice.values)
                      ButtonSegment(value: choice, label: Text(choice.name)),
                  ],
                  selected: {ref.watch(themeProvider)},
                  onSelectionChanged: (choice) =>
                      ref.read(themeProvider.notifier).select(choice.first),
                ),
              ],
            ),
    );
  }
}
