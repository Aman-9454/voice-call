class ApiConstants {
  /// The deployed backend. To use one on your computer instead, pass
  /// --dart-define=API_BASE_URL=http://YOUR_LAN_IP:3000/api
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://voice-call-production-d678448b.up.railway.app/api',
  );

  /// The same server's WebSocket, which sends live call updates.
  static String get socketUrl {
    final api = Uri.parse(baseUrl);
    return api
        .replace(scheme: api.scheme == 'https' ? 'wss' : 'ws', path: '/ws')
        .toString();
  }

  static const String register = '/auth/register';
  static const String login = '/auth/login';
  static const String me = '/users/me';
  static const String settings = '/settings';
  static const String notes = '/notes';

  static const String calls = '/calls';
  static String call(String id) => '/calls/$id';
  static String answerCall(String id) => '/calls/$id/answer';
  static String declineCall(String id) => '/calls/$id/decline';
  static String endCall(String id) => '/calls/$id/end';
}
