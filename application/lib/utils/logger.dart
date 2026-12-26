import 'dart:convert';

import 'package:flutter/foundation.dart';

void appLog(dynamic message) {
  // debugPrint wraps long lines, which print() lets Android cut off
  if (kDebugMode) debugPrint('$message', wrapWidth: 800);
}

/// Never printed: these would let anyone reading the log use the account.
const _secretKeys = {'password', 'token'};

Object? _hideSecrets(Object? value) => switch (value) {
  Map() => {
    for (final e in value.entries)
      e.key: _secretKeys.contains(e.key) ? '***' : _hideSecrets(e.value),
  },
  List() => value.map(_hideSecrets).toList(),
  _ => value,
};

String _pretty(Object? body) {
  try {
    return const JsonEncoder.withIndent('  ').convert(_hideSecrets(body));
  } catch (_) {
    return '$body';
  }
}

/// Prints one API call: its URL, request body and response body.
void logApi({
  required String method,
  required Uri url,
  Object? request,
  int? status,
  Object? response,
  Object? error,
}) {
  if (!kDebugMode) return;
  appLog(
    [
      '${error == null ? '✅' : '❌'} $method $url  [${status ?? 'no response'}]',
      if (request != null) 'Request: ${_pretty(request)}',
      'Response: ${response == null ? '$error' : _pretty(response)}',
    ].join('\n'),
  );
}

/// Prints one message received over the WebSocket.
void logSocket(String url, Object message) {
  if (kDebugMode) appLog('✅ WS $url\nResponse: ${_pretty(message)}');
}
