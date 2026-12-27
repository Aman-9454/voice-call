import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../constants/app_strings.dart';
import '../../../services/call_audio_service.dart';
import '../../../services/call_socket_service.dart';
import '../../../services/network_exceptions.dart';
import '../../../utils/logger.dart';
import '../models/call.dart';
import '../providers/call_provider.dart';

/// [handedOver]: the assistant has the call, and this phone is only waiting for
/// it to finish.
enum _Phase { incoming, connecting, ringing, active, handedOver, over }

class CallScreen extends ConsumerStatefulWidget {
  const CallScreen.outgoing({super.key, required String this.email})
    : call = null;

  const CallScreen.incoming({super.key, required Call this.call})
    : email = null;

  final String? email;
  final Call? call;

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen> {
  // Read once: ref is not usable while the screen is being disposed
  late final CallRepository _calls;
  late final CallAudio _audio;
  late _Phase _phase = widget.call == null
      ? _Phase.connecting
      : _Phase.incoming;
  late String _who = widget.call?.callerName ?? widget.email!;
  late String? _callId = widget.call?.id;
  String _message = '';
  bool _muted = false;
  bool _speaker = false;
  bool _assistant = false;
  StreamSubscription<CallSocketEvent>? _events;
  Timer? _autoClose;

  @override
  void initState() {
    super.initState();
    _calls = ref.read(callProvider);
    _audio = ref.read(callAudioProvider)();
    _events = ref.read(callSocketProvider).events.listen(_onEvent);
    if (widget.call == null) {
      _startOutgoing();
    } else {
      // The caller may have hung up before this screen opened
      _checkStatus();
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _autoClose?.cancel();
    // Covers the back button: leaving the screen always ends the call
    if (_phase == _Phase.incoming) {
      _quietly(_calls.decline(_callId!));
    } else if (_phase != _Phase.over && _phase != _Phase.handedOver) {
      _release();
    }
    super.dispose();
  }

  Future<void> _quietly(Future<void> work) async {
    try {
      await work;
    } catch (e) {
      appLog('Ignored while ending a call: $e');
    }
  }

  void _release() {
    final id = _callId;
    if (id != null) _quietly(_calls.endCall(id));
    _quietly(_audio.close());
  }

  /// [endCall] is false when this phone has nothing to hang up.
  /// [closes] is false for a problem the person should have time to read.
  void _finish(String message, {bool endCall = true, bool closes = true}) {
    if (!mounted || _phase == _Phase.over) return;
    _events?.cancel();
    if (endCall) {
      _release();
    } else {
      _quietly(_audio.close());
    }
    setState(() {
      _phase = _Phase.over;
      _message = message;
    });
    if (closes) _autoClose = Timer(const Duration(seconds: 2), _closeScreen);
  }

  void _closeScreen() {
    if (!mounted) return;
    final route = ModalRoute.of(context);
    // Already on its way out if the person pressed Close
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  Future<void> _startOutgoing() async {
    try {
      final (call, room) = await _calls.startCall(widget.email!);
      if (!mounted || _phase == _Phase.over) {
        // Hung up before the server replied
        await _quietly(_calls.endCall(call.id));
        return;
      }
      setState(() {
        _callId = call.id;
        _who = call.calleeName;
        _phase = _Phase.ringing;
      });
      // An update may have arrived before the call's id was known
      _checkStatus();
      await _join(room);
    } on NetworkException catch (e) {
      _finish(e.message, closes: false);
    }
  }

  Future<void> _accept() async {
    setState(() => _phase = _Phase.connecting);
    try {
      final (_, room) = await _calls.answer(_callId!);
      if (!mounted || _phase == _Phase.over) return;
      await _join(room);
    } on NetworkException catch (e) {
      _finish(e.message, closes: false);
    }
  }

  Future<void> _join(RoomAccess room) async {
    try {
      await _audio.connect(
        room.url,
        room.token,
        onOtherJoined: () {
          if (mounted && _phase != _Phase.over) {
            setState(() => _phase = _Phase.active);
          }
        },
        onEnded: () => _finish('Call ended'),
      );
    } on CallServerException catch (e) {
      appLog('$e');
      _finish('Could not reach the call server.', closes: false);
    } catch (e) {
      appLog('Audio failed: $e');
      _finish(
        'Could not start audio. Check microphone permission.',
        closes: false,
      );
    }
  }

  void _onEvent(CallSocketEvent event) {
    switch (event) {
      case CallChanged(:final call) when call.id == _callId:
        _apply(call);
      // Catch up on anything sent while the connection was down
      case SocketConnected():
        _checkStatus();
      default:
    }
  }

  void _apply(Call call) {
    if (_phase == _Phase.handedOver) {
      if (!call.isOver) return;
      _finish(
        call.status == 'completed'
            ? 'Your assistant finished the call'
            : 'Missed call',
        endCall: false,
      );
    } else if (call.isOver) {
      _finish(call.status == 'completed' ? 'Call ended' : 'No answer');
    } else if (_phase == _Phase.incoming && call.status != 'ringing') {
      if (call.withAssistant) {
        setState(() => _phase = _Phase.handedOver);
      } else {
        _finish('Answered on another device', endCall: false);
      }
    } else if (call.withAssistant && !_assistant) {
      setState(() => _assistant = true);
    }
  }

  Future<void> _checkStatus() async {
    final id = _callId;
    if (id == null) return;
    try {
      final call = await _calls.getCall(id);
      if (mounted) _apply(call);
    } on NetworkException catch (_) {
      // The next update or reconnect will correct it
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _quietly(_audio.setMuted(_muted));
  }

  void _toggleSpeaker() {
    setState(() => _speaker = !_speaker);
    _quietly(_audio.setSpeaker(_speaker));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final label = switch (_phase) {
      _Phase.incoming => 'Incoming call',
      _Phase.connecting => 'Connecting…',
      _Phase.ringing => _assistant ? 'Connecting the assistant…' : 'Ringing…',
      _Phase.active => _assistant ? 'Talking to their assistant' : 'On call',
      _Phase.handedOver => 'Your assistant is answering',
      _Phase.over => _message,
    };

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            // Keeps everything centred even when no row spans the screen
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              const CircleAvatar(
                radius: 48,
                child: Icon(Icons.person, size: 48),
              ),
              const SizedBox(height: 16),
              Text(
                _who,
                textAlign: TextAlign.center,
                style: text.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center),
              const Spacer(),
              if (_phase == _Phase.active)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton.filledTonal(
                      tooltip: _muted ? 'Unmute' : 'Mute',
                      icon: Icon(_muted ? Icons.mic_off : Icons.mic),
                      onPressed: _toggleMute,
                    ),
                    IconButton.filledTonal(
                      tooltip: 'Speaker',
                      isSelected: _speaker,
                      icon: Icon(
                        _speaker ? Icons.volume_up : Icons.volume_down,
                      ),
                      onPressed: _toggleSpeaker,
                    ),
                  ],
                ),
              const SizedBox(height: 24),
              if (_phase == _Phase.over || _phase == _Phase.handedOver)
                Center(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(AppStrings.close),
                  ),
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    if (_phase == _Phase.incoming)
                      FilledButton.icon(
                        onPressed: _accept,
                        icon: const Icon(Icons.call),
                        label: const Text(AppStrings.accept),
                      ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.call_end),
                      label: Text(
                        _phase == _Phase.incoming
                            ? AppStrings.decline
                            : AppStrings.end,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
