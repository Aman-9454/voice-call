import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../constants/api_constants.dart';
import '../constants/app_keys.dart';
import '../modules/call/models/call.dart';
import '../utils/logger.dart';
import 'sharedpreferences_service.dart';

sealed class CallSocketEvent {}

/// The connection is up. Anything that changed while it was down was missed.
class SocketConnected extends CallSocketEvent {}

class SocketDisconnected extends CallSocketEvent {}

/// A call started ringing, or changed state.
class CallChanged extends CallSocketEvent {
  CallChanged(this.call);
  final Call call;
}

/// The assistant finished writing notes for a call that was missed.
class NoteReceived extends CallSocketEvent {
  NoteReceived(this.callerName);
  final String callerName;
}

/// Live call updates from the server.
abstract class CallSocket {
  Stream<CallSocketEvent> get events;

  /// Drops the current connection and opens a new one.
  void reconnect();
  void close();
}

/// Stays connected over a WebSocket, retrying when the connection drops.
class CallSocketService implements CallSocket {
  CallSocketService() {
    _open();
  }

  final _events = StreamController<CallSocketEvent>.broadcast();
  WebSocket? _socket;
  Timer? _retry;
  int _failures = 0;
  bool _opening = false;
  bool _closed = false;

  @override
  Stream<CallSocketEvent> get events => _events.stream;

  Future<void> _open() async {
    if (_closed || _opening) return;
    _opening = true;
    _retry?.cancel();
    final url = ApiConstants.socketUrl;
    try {
      final prefs = await SharedPreferencesService.getInstance();
      final token = prefs.getString(AppKeys.token);
      if (token == null) return;
      final socket = await WebSocket.connect(
        url,
        headers: {'Authorization': 'Bearer $token'},
        customClient: HttpClient()
          ..connectionTimeout = const Duration(seconds: 15),
      );
      if (_closed) {
        await socket.close();
        return;
      }
      // Notices a connection that died without being closed
      socket.pingInterval = const Duration(seconds: 20);
      _socket = socket;
      _failures = 0;
      appLog('✅ WebSocket connected $url');
      _events.add(SocketConnected());
      socket.listen(
        _onMessage,
        onError: (Object e) => appLog('❌ WebSocket $url\n$e'),
        onDone: () => _onDone(socket),
      );
    } catch (e) {
      appLog('❌ WebSocket $url\n$e');
      _lost();
    } finally {
      _opening = false;
    }
  }

  void _onMessage(dynamic data) {
    try {
      final message = jsonDecode(data as String) as Map<String, dynamic>;
      logSocket(ApiConstants.socketUrl, message);
      if (message['type'] == 'call') {
        _events.add(CallChanged(Call.fromJson(message['call'])));
      } else if (message['type'] == 'note') {
        _events.add(NoteReceived(message['note']['callerName'] as String));
      }
    } catch (e) {
      appLog('❌ Unreadable WebSocket message: $e');
    }
  }

  void _onDone(WebSocket socket) {
    // An older socket replaced by reconnect() is not a loss
    if (_socket != socket) return;
    _socket = null;
    appLog('❌ WebSocket closed (${socket.closeCode})');
    _lost();
  }

  void _lost() {
    if (_closed) return;
    _events.add(SocketDisconnected());
    // 1, 2, 4, 8, 16, then every 30 seconds
    final wait = Duration(seconds: min(30, 1 << min(_failures++, 5)));
    _retry?.cancel();
    _retry = Timer(wait, _open);
  }

  @override
  void reconnect() {
    if (_closed) return;
    _failures = 0;
    final old = _socket;
    _socket = null;
    old?.close();
    _open();
  }

  @override
  void close() {
    _closed = true;
    _retry?.cancel();
    _socket?.close();
    _events.close();
  }
}
