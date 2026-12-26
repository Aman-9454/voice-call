import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

/// The call server (LiveKit) could not be reached.
class CallServerException implements Exception {
  CallServerException(this.cause);
  final Object cause;

  @override
  String toString() => 'Call server unreachable: $cause';
}

/// The live audio of one call.
abstract class CallAudio {
  Future<void> connect(
    String url,
    String token, {
    required VoidCallback onOtherJoined,
    required VoidCallback onEnded,
  });
  Future<void> setMuted(bool muted);
  Future<void> setSpeaker(bool on);
  Future<void> close();
}

class LiveKitAudio implements CallAudio {
  final Room _room = Room();
  EventsListener<RoomEvent>? _listener;
  bool _closed = false;

  @override
  Future<void> connect(
    String url,
    String token, {
    required VoidCallback onOtherJoined,
    required VoidCallback onEnded,
  }) async {
    _listener = _room.createListener()
      ..on<ParticipantConnectedEvent>((_) => onOtherJoined())
      ..on<ParticipantDisconnectedEvent>((_) => onEnded())
      ..on<RoomDisconnectedEvent>((_) => onEnded());

    try {
      await _room.connect(url, token);
    } catch (e) {
      throw CallServerException(e);
    }
    // The user may have hung up while we were connecting
    if (_closed) return _room.disconnect();
    await _room.localParticipant?.setMicrophoneEnabled(true);
    if (_room.remoteParticipants.isNotEmpty) onOtherJoined();
  }

  @override
  Future<void> setMuted(bool muted) async {
    await _room.localParticipant?.setMicrophoneEnabled(!muted);
  }

  @override
  Future<void> setSpeaker(bool on) =>
      AudioManager.instance.setSpeakerOutputPreferred(on);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _listener?.dispose();
    await _room.disconnect();
    await _room.dispose();
  }
}
