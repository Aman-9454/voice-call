import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

/// Pass --dart-define=API_URL=http://YOUR_LAN_IP:3000 for a real phone.
String defaultApiUrl() {
  const fromBuild = String.fromEnvironment('API_URL');
  if (fromBuild.isNotEmpty) return fromBuild;
  // The Android emulator reaches the computer at 10.0.2.2
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'http://10.0.2.2:3000'
      : 'http://localhost:3000';
}

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;

  @override
  String toString() => message;
}

abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String? token);
}

class SecureTokenStore implements TokenStore {
  static const _key = 'auth_token';
  // The data protection keychain needs a signed macOS build
  static const _storage = FlutterSecureStorage(
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? token) => token == null
      ? _storage.delete(key: _key)
      : _storage.write(key: _key, value: token);
}

class Call {
  Call.fromJson(Map<String, dynamic> json)
    : id = json['id'] as String,
      status = json['status'] as String,
      callerName = json['caller']['name'] as String,
      calleeName = json['callee']['name'] as String;

  final String id;
  final String status;
  final String callerName;
  final String calleeName;

  bool get isOver => status == 'missed' || status == 'completed';
}

/// What the app needs to join a call's audio room.
class RoomAccess {
  RoomAccess.fromJson(Map<String, dynamic> json)
    : url = json['url'] as String,
      token = json['token'] as String;

  final String url;
  final String token;
}

/// Holds the signed-in session. Listeners are told when it starts or ends.
class Api extends ChangeNotifier {
  Api({String? baseUrl, http.Client? client, TokenStore? store})
    : baseUrl = baseUrl ?? defaultApiUrl(),
      _client = client ?? http.Client(),
      _store = store ?? SecureTokenStore();

  final String baseUrl;
  final http.Client _client;
  final TokenStore _store;
  String? _token;

  bool get signedIn => _token != null;

  Future<void> restore() async {
    try {
      _token = await _store.read();
    } catch (e) {
      debugPrint('Could not read the saved login: $e');
    }
    notifyListeners();
  }

  Future<void> _setToken(String? token) async {
    _token = token;
    notifyListeners();
    try {
      await _store.write(token);
    } catch (e) {
      // Still signed in until the app closes
      debugPrint('Could not save the login: $e');
    }
  }

  Future<void> logout() => _setToken(null);

  Future<Map<String, dynamic>> _send(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final request = http.Request(method, Uri.parse('$baseUrl/api$path'));
    final sentToken = _token;
    if (sentToken != null) {
      request.headers['Authorization'] = 'Bearer $sentToken';
    }
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    final Map<String, dynamic> data;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(const Duration(seconds: 10)),
      );
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('Cannot reach the server at $baseUrl');
    }

    if (response.statusCode >= 400) {
      if (response.statusCode == 401 && sentToken != null) await logout();
      final details = data['details'] as List<dynamic>?;
      final message = details == null || details.isEmpty
          ? data['error'] as String? ?? 'Request failed'
          : '${details.first['field']}: ${details.first['message']}';
      throw ApiException(message, response.statusCode);
    }
    return data;
  }

  Future<void> login(String email, String password) async {
    final data = await _send('POST', '/auth/login', {
      'email': email,
      'password': password,
    });
    await _setToken(data['token'] as String);
  }

  Future<void> register(String name, String email, String password) async {
    final data = await _send('POST', '/auth/register', {
      'name': name,
      'email': email,
      'password': password,
    });
    await _setToken(data['token'] as String);
  }

  Future<String> myEmail() async =>
      (await _send('GET', '/users/me'))['user']['email'] as String;

  Future<Map<String, dynamic>> settings() async =>
      (await _send('GET', '/settings'))['settings'] as Map<String, dynamic>;

  Future<void> saveSettings(Map<String, dynamic> changes) =>
      _send('PATCH', '/settings', changes);

  Future<(Call, RoomAccess)> startCall(String email) async =>
      _withRoom(await _send('POST', '/calls', {'email': email}));

  Future<(Call, RoomAccess)> answer(String id) async =>
      _withRoom(await _send('POST', '/calls/$id/answer'));

  Future<Call?> incoming() async {
    final call = (await _send('GET', '/calls/incoming'))['call'];
    return call == null ? null : Call.fromJson(call as Map<String, dynamic>);
  }

  Future<Call> getCall(String id) async =>
      Call.fromJson((await _send('GET', '/calls/$id'))['call']);

  Future<void> decline(String id) => _send('POST', '/calls/$id/decline');

  Future<void> endCall(String id) => _send('POST', '/calls/$id/end');

  (Call, RoomAccess) _withRoom(Map<String, dynamic> data) =>
      (Call.fromJson(data['call']), RoomAccess.fromJson(data['livekit']));
}
