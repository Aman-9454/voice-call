import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../call_audio.dart';

enum _Phase { incoming, connecting, ringing, active, over }

class CallScreen extends StatefulWidget {
  const CallScreen.outgoing({
    super.key,
    required this.api,
    required this.audio,
    required String this.email,
  }) : call = null;

  const CallScreen.incoming({
    super.key,
    required this.api,
    required this.audio,
    required Call this.call,
  }) : email = null;

  final Api api;
  final CallAudio audio;
  final String? email;
  final Call? call;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late _Phase _phase = widget.call == null
      ? _Phase.connecting
      : _Phase.incoming;
  late String _who = widget.call?.callerName ?? widget.email!;
  late String? _callId = widget.call?.id;
  String _message = '';
  bool _muted = false;
  bool _speaker = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _checkStatus());
    if (widget.call == null) _startOutgoing();
  }

  @override
  void dispose() {
    _poll?.cancel();
    // Covers the back button: leaving the screen always ends the call
    if (_phase == _Phase.incoming) {
      _quietly(widget.api.decline(_callId!));
    } else if (_phase != _Phase.over) {
      _release();
    }
    super.dispose();
  }

  Future<void> _quietly(Future<void> work) async {
    try {
      await work;
    } catch (e) {
      debugPrint('Ignored while ending a call: $e');
    }
  }

  void _release() {
    final id = _callId;
    if (id != null) _quietly(widget.api.endCall(id));
    _quietly(widget.audio.close());
  }

  void _finish(String message) {
    if (!mounted || _phase == _Phase.over) return;
    _poll?.cancel();
    _release();
    setState(() {
      _phase = _Phase.over;
      _message = message;
    });
  }

  Future<void> _startOutgoing() async {
    try {
      final (call, room) = await widget.api.startCall(widget.email!);
      if (!mounted || _phase == _Phase.over) {
        // Hung up before the server replied
        await _quietly(widget.api.endCall(call.id));
        return;
      }
      setState(() {
        _callId = call.id;
        _who = call.calleeName;
        _phase = _Phase.ringing;
      });
      await _join(room);
    } on ApiException catch (e) {
      _finish(e.message);
    }
  }

  Future<void> _accept() async {
    setState(() => _phase = _Phase.connecting);
    try {
      final (_, room) = await widget.api.answer(_callId!);
      if (!mounted || _phase == _Phase.over) return;
      await _join(room);
    } on ApiException catch (e) {
      _finish(e.message);
    }
  }

  Future<void> _join(RoomAccess room) async {
    try {
      await widget.audio.connect(
        room.url,
        room.token,
        onOtherJoined: () {
          if (mounted && _phase != _Phase.over) {
            setState(() => _phase = _Phase.active);
          }
        },
        onEnded: () => _finish('Call ended'),
      );
    } catch (e) {
      debugPrint('Audio failed: $e');
      _finish('Could not start audio. Check microphone permission.');
    }
  }

  Future<void> _checkStatus() async {
    final id = _callId;
    if (id == null) return;
    try {
      final call = await widget.api.getCall(id);
      if (call.isOver) {
        _finish(call.status == 'completed' ? 'Call ended' : 'No answer');
      } else if (_phase == _Phase.incoming && call.status != 'ringing') {
        _finish('Answered on another device');
      }
    } on ApiException catch (_) {
      // A missed check is fine, the next one will retry
    }
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _quietly(widget.audio.setMuted(_muted));
  }

  void _toggleSpeaker() {
    setState(() => _speaker = !_speaker);
    _quietly(widget.audio.setSpeaker(_speaker));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final label = switch (_phase) {
      _Phase.incoming => 'Incoming call',
      _Phase.connecting => 'Connecting…',
      _Phase.ringing => 'Ringing…',
      _Phase.active => 'On call',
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
              if (_phase == _Phase.over)
                Center(
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Close'),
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
                        label: const Text('Accept'),
                      ),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.call_end),
                      label: Text(
                        _phase == _Phase.incoming ? 'Decline' : 'End',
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
