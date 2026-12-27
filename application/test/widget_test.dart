import 'dart:async';
import 'dart:convert';

import 'package:application/constants/app_keys.dart';
import 'package:application/main.dart';
import 'package:application/modules/call/models/call.dart';
import 'package:application/modules/call/providers/call_provider.dart';
import 'package:application/services/api_service.dart';
import 'package:application/services/call_audio_service.dart';
import 'package:application/services/call_socket_service.dart';
import 'package:application/utils/theme/palette.dart';
import 'package:application/utils/theme/theme_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudio implements CallAudio {
  bool connected = false;
  bool closed = false;
  bool serverDown = false;
  VoidCallback? join;

  @override
  Future<void> connect(
    String url,
    String token, {
    required VoidCallback onOtherJoined,
    required VoidCallback onEnded,
  }) async {
    if (serverDown) throw CallServerException('refused');
    connected = true;
    join = onOtherJoined;
  }

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> setSpeaker(bool on) async {}

  @override
  Future<void> close() async => closed = true;
}

class FakeSocket implements CallSocket {
  final _events = StreamController<CallSocketEvent>.broadcast();

  void send(CallSocketEvent event) => _events.add(event);

  @override
  Stream<CallSocketEvent> get events => _events.stream;

  @override
  void reconnect() {}

  @override
  void close() {}
}

Map<String, dynamic> callJson(String status) => {
  'id': 'call1',
  'status': status,
  'caller': {'id': 'a', 'name': 'Asha'},
  'callee': {'id': 'b', 'name': 'Bilal'},
};

/// A pretend backend. `requests` records what the app asked for.
class FakeServer implements HttpClientAdapter {
  final requests = <String>[];
  String status = 'ringing';
  bool wrongPassword = false;
  bool expired = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final route = '${options.method} ${options.uri.path}';
    requests.add(route);
    var code = 200;
    final room = {'url': 'ws://test', 'token': 't'};
    Object body = switch (route) {
      'POST /api/auth/login' => {'token': 'jwt'},
      'GET /api/users/me' => {
        'user': {'email': 'me@example.com'},
      },
      'POST /api/calls' || 'POST /api/calls/call1/answer' => {
        'call': callJson(status),
        'livekit': room,
      },
      'GET /api/notes' => {
        'notes': [
          {
            'id': 'n1',
            'callerName': 'Asha',
            'summary': 'Asha wants a call back.',
            'urgency': 'high',
            'callbackTime': 'After 5',
            'actionItems': ['Call Asha'],
            'transcript': [
              {'speaker': 'caller', 'text': 'Please call me.'},
            ],
            'createdAt': '2026-12-27T05:00:00.000Z',
          },
        ],
      },
      _ => {'call': callJson(status)},
    };
    if (wrongPassword && route == 'POST /api/auth/login') {
      code = 401;
      body = {'error': 'Wrong email or password'};
    }
    if (expired && route == 'GET /api/users/me') {
      code = 401;
      body = {'error': 'Invalid or expired token'};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      code,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late FakeServer server;
  late FakeAudio audio;
  late FakeSocket socket;

  setUp(() {
    server = FakeServer();
    audio = FakeAudio();
    socket = FakeSocket();
    ApiService.dio.httpClientAdapter = server;
  });

  Future<void> start(WidgetTester tester, {String? token}) async {
    SharedPreferences.setMockInitialValues({AppKeys.token: ?token});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          callAudioProvider.overrideWithValue(() => audio),
          callSocketProvider.overrideWithValue(socket),
          // The real theme downloads its font, which tests cannot do
          appThemeProvider.overrideWithValue(
            ThemeData(extensions: const [Palette.greenTheme]),
          ),
        ],
        child: const MyApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Removes the app so its polling timers stop, then lets the hang-up
  // request sent on the way out finish
  Future<void> stop(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle(const Duration(seconds: 1));
  }

  Future<void> logIn(WidgetTester tester) async {
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'me@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Password'),
      'password123',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
  }

  /// The server pushes a change to the test call.
  Future<void> push(WidgetTester tester, String status) async {
    server.status = status;
    socket.send(CallChanged(Call.fromJson(callJson(status))));
    await tester.pumpAndSettle();
  }

  Future<void> placeCall(WidgetTester tester) async {
    await tester.enterText(find.byType(TextField), 'bilal@example.com');
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
  }

  testWidgets('logging in opens the home screen', (tester) async {
    await start(tester);
    await logIn(tester);
    expect(find.text('You are me@example.com'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a wrong password shows the server message', (tester) async {
    server.wrongPassword = true;
    await start(tester);
    await logIn(tester);
    expect(find.text('Wrong email or password'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an expired login returns to the login screen', (tester) async {
    server.expired = true;
    await start(tester, token: 'old');
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('outgoing call rings, connects, then ends', (tester) async {
    await start(tester, token: 'jwt');
    await placeCall(tester);
    expect(find.text('Ringing…'), findsOneWidget);
    expect(audio.connected, isTrue);

    audio.join!();
    await tester.pump();
    expect(find.text('On call'), findsOneWidget);

    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/calls/call1/end'));
    expect(audio.closed, isTrue);
    await stop(tester);
  });

  testWidgets('an unreachable call server says so', (tester) async {
    audio.serverDown = true;
    await start(tester, token: 'jwt');
    await placeCall(tester);
    expect(find.text('Could not reach the call server.'), findsOneWidget);
    expect(server.requests, contains('POST /api/calls/call1/end'));
    await stop(tester);
  });

  testWidgets('an unanswered call shows No answer', (tester) async {
    await start(tester, token: 'jwt');
    await placeCall(tester);

    await push(tester, 'missed');
    expect(find.text('No answer'), findsOneWidget);
    expect(audio.closed, isTrue);
    await stop(tester);
  });

  testWidgets('a reconnect catches up on a missed update', (tester) async {
    await start(tester, token: 'jwt');
    await placeCall(tester);

    server.status = 'missed';
    socket.send(SocketConnected());
    await tester.pumpAndSettle();
    expect(find.text('No answer'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('incoming call can be accepted', (tester) async {
    await start(tester, token: 'jwt');
    await push(tester, 'ringing');
    expect(find.text('Incoming call'), findsOneWidget);
    expect(find.text('Asha'), findsOneWidget);

    server.status = 'answered';
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    audio.join!();
    await tester.pump();
    expect(find.text('On call'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('incoming call can be declined, and stays gone', (tester) async {
    await start(tester, token: 'jwt');
    await push(tester, 'ringing');
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/calls/call1/decline'));
    expect(audio.connected, isFalse);

    // The server repeats ringing calls after a reconnect
    await push(tester, 'ringing');
    expect(find.text('Incoming call'), findsNothing);
    await stop(tester);
  });

  testWidgets('a cancelled incoming call closes itself', (tester) async {
    await start(tester, token: 'jwt');
    await push(tester, 'ringing');
    await push(tester, 'missed');
    expect(find.text('No answer'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('an unanswered call moves to the assistant', (tester) async {
    await start(tester, token: 'jwt');
    await placeCall(tester);

    await push(tester, 'assistant');
    expect(find.text('Connecting the assistant…'), findsOneWidget);
    audio.join!();
    await tester.pump();
    expect(find.text('Talking to their assistant'), findsOneWidget);

    await tester.tap(find.text('End'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/calls/call1/end'));
    await stop(tester);
  });

  testWidgets('the assistant taking over does not end the call', (tester) async {
    await start(tester, token: 'jwt');
    await push(tester, 'ringing');
    await push(tester, 'assistant');
    expect(find.text('Your assistant is answering'), findsOneWidget);

    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    expect(server.requests, isNot(contains('POST /api/calls/call1/end')));
    expect(server.requests, isNot(contains('POST /api/calls/call1/decline')));
    await stop(tester);
  });

  testWidgets('the screen follows the assistant and closes when it is done', (
    tester,
  ) async {
    await start(tester, token: 'jwt');
    await push(tester, 'ringing');
    await push(tester, 'assistant');
    await push(tester, 'completed');
    expect(find.text('Your assistant finished the call'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Your assistant finished the call'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Call'), findsOneWidget);
    expect(server.requests, isNot(contains('POST /api/calls/call1/end')));
    await stop(tester);
  });

  testWidgets('an ended call screen closes by itself, an error stays', (
    tester,
  ) async {
    await start(tester, token: 'jwt');
    await placeCall(tester);
    await push(tester, 'completed');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Call ended'), findsNothing);

    audio.serverDown = true;
    server.status = 'ringing';
    await placeCall(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('Could not reach the call server.'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('call notes are listed and open to the conversation', (
    tester,
  ) async {
    await start(tester, token: 'jwt');
    await tester.tap(find.byTooltip('Call notes'));
    await tester.pumpAndSettle();
    expect(find.text('Asha wants a call back.'), findsOneWidget);
    expect(find.text('Urgent'), findsOneWidget);

    await tester.tap(find.text('Asha'));
    await tester.pumpAndSettle();
    expect(find.text('Call back: After 5'), findsOneWidget);
    expect(find.text('Asha: Please call me.'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('a new note is announced', (tester) async {
    await start(tester, token: 'jwt');
    socket.send(NoteReceived('Asha'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('New call note'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 3));
    await stop(tester);
  });

  testWidgets('nothing is polled while waiting for calls', (tester) async {
    await start(tester, token: 'jwt');
    final before = server.requests.length;
    await tester.pump(const Duration(seconds: 30));
    expect(server.requests.length, before);

    socket.send(SocketDisconnected());
    await tester.pumpAndSettle();
    expect(find.textContaining('Not connected'), findsOneWidget);
    await stop(tester);
  });
}
