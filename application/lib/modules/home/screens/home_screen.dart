import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_strings.dart';
import '../../../roots/routes.dart';
import '../../../services/call_socket_service.dart';
import '../../../services/network_exceptions.dart';
import '../../../utils/session_mannager.dart';
import '../../../utils/snackbar_util.dart';
import '../../../utils/ui_actions.dart';
import '../../auth/providers/auth_provider.dart';
import '../../call/providers/call_provider.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _email = TextEditingController();
  late final CallSocket _socket;
  StreamSubscription<CallSocketEvent>? _events;
  AppLifecycleListener? _lifecycle;
  bool _inCall = false;
  String? _lastIncomingId;
  String? _myEmail;
  String? _problem;

  @override
  void initState() {
    super.initState();
    // Listening keeps the connection open for as long as this screen exists.
    // Until push notifications are added, calls ring only while the app is open.
    _socket = ref.listenManual(callSocketProvider, (_, _) {}).read();
    _events = _socket.events.listen(_onEvent);
    // The phone may have dropped the connection while the app was hidden
    _lifecycle = AppLifecycleListener(onResume: _socket.reconnect);
    _loadMe();
  }

  @override
  void dispose() {
    _events?.cancel();
    _lifecycle?.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    try {
      final email = await ref.read(authProvider).myEmail();
      if (mounted) setState(() => _myEmail = email);
    } on NetworkException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    }
  }

  void _onEvent(CallSocketEvent event) {
    if (!mounted) return;
    switch (event) {
      case SocketConnected():
        setState(() => _problem = null);
        if (_myEmail == null) _loadMe();
      case SocketDisconnected():
        setState(
          () => _problem = 'Not connected. Calls cannot ring right now.',
        );
        // Signs out if the server no longer accepts this login
        _loadMe();
      case CallChanged(:final call):
        // The server repeats a ringing call after a reconnect
        if (call.status == 'ringing' &&
            !_inCall &&
            call.id != _lastIncomingId) {
          _lastIncomingId = call.id;
          _openCall(AppRoutes.incomingCall, call);
        }
      case NoteReceived(:final callerName):
        SnackbarUtil.showSuccess(AppStrings.newNote, 'From $callerName');
    }
  }

  Future<void> _openCall(String route, Object args) async {
    _inCall = true;
    await Navigator.of(context).pushNamed(route, arguments: args);
    _inCall = false;
  }

  void _call() {
    final email = _email.text.trim();
    if (email.isEmpty) return;
    hideKeyboard();
    _openCall(AppRoutes.outgoingCall, email);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppStrings.appName),
        actions: [
          IconButton(
            tooltip: AppStrings.callNotes,
            icon: const Icon(Icons.description_outlined),
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.notes),
          ),
          IconButton(
            tooltip: AppStrings.assistantSettings,
            icon: const Icon(Icons.support_agent),
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
          ),
          IconButton(
            tooltip: AppStrings.logout,
            icon: const Icon(Icons.logout),
            onPressed: SessionManager.forceLogout,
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
            label: const Text(AppStrings.call),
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
