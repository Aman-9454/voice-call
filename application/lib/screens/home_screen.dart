import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../call_audio.dart';
import 'call_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.api, required this.createAudio});

  final Api api;
  final CallAudio Function() createAudio;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _email = TextEditingController();
  Timer? _poll;
  bool _checking = false;
  String? _myEmail;
  String? _problem;

  @override
  void initState() {
    super.initState();
    // Until push notifications are added, calls arrive only while this is open
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _check());
    // The first check needs the route, which is not available inside initState
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _email.dispose();
    super.dispose();
  }

  bool get _onTop => mounted && (ModalRoute.of(context)?.isCurrent ?? true);

  Future<void> _check() async {
    if (_checking || !_onTop) return;
    _checking = true;
    try {
      _myEmail ??= await widget.api.myEmail();
      final call = await widget.api.incoming();
      if (!mounted) return;
      setState(() => _problem = null);
      if (call != null && _onTop) {
        _open(
          CallScreen.incoming(
            api: widget.api,
            audio: widget.createAudio(),
            call: call,
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      _checking = false;
    }
  }

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _call() {
    final email = _email.text.trim();
    if (email.isEmpty) return;
    FocusScope.of(context).unfocus();
    _open(
      CallScreen.outgoing(
        api: widget.api,
        audio: widget.createAudio(),
        email: email,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voice Call'),
        actions: [
          IconButton(
            tooltip: 'Assistant settings',
            icon: const Icon(Icons.support_agent),
            onPressed: () => _open(SettingsScreen(api: widget.api)),
          ),
          IconButton(
            tooltip: 'Log out',
            icon: const Icon(Icons.logout),
            onPressed: widget.api.logout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_myEmail != null) Text('You are $_myEmail'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(labelText: "Friend's email"),
            onSubmitted: (_) => _call(),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _call,
            icon: const Icon(Icons.call),
            label: const Text('Call'),
          ),
          if (_problem != null) ...[
            const SizedBox(height: 16),
            Text(
              _problem!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
    );
  }
}
