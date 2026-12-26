import 'dart:convert';

import 'package:application/api.dart';
import 'package:application/call_audio.dart';
import 'package:application/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

class MemoryStore implements TokenStore {
  MemoryStore([this.token]);
  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String? value) async => token = value;
}

class FakeAudio implements CallAudio {
  bool connected = false;
  bool closed = false;
  VoidCallback? join;
  VoidCallback? end;

  @override
  Future<void> connect(
    String url,
    String token, {
    required VoidCallback onOtherJoined,
    required VoidCallback onEnded,
  }) async {
    connected = true;
    join = onOtherJoined;
    end = onEnded;
  }

  @override
  Future<void> setMuted(bool muted) async {}

  @override
  Future<void> setSpeaker(bool on) async {}

  @override
  Future<void> close() async => closed = true;
}

Map<String, dynamic> callJson(String status) => {
  'id': 'call1',
  'status': status,
  'caller': {'id': 'a', 'name': 'Asha'},
  'callee': {'id': 'b', 'name': 'Bilal'},
};

/// A pretend backend. `requests` records what the app asked for.
class FakeServer {
  final requests = <String>[];
  String status = 'ringing';
  bool incoming = false;

  late final client = MockClient((request) async {
    final route = '${request.method} ${request.url.path}';
    requests.add(route);
    final room = {'url': 'ws://test', 'token': 't'};
    final body = switch (route) {
      'POST /api/auth/login' => {'token': 'jwt'},
      'GET /api/users/me' => {
        'user': {'email': 'me@example.com'},
      },
      'GET /api/calls/incoming' => {
        'call': incoming && status == 'ringing' ? callJson(status) : null,
      },
      'POST /api/calls' || 'POST /api/calls/call1/answer' => {
        'call': callJson(status),
        'livekit': room,
      },
      _ => {'call': callJson(status)},
    };
    return http.Response(jsonEncode(body), 200);
  });
}

void main() {
  late FakeServer server;
  late FakeAudio audio;

  setUp(() {
    server = FakeServer();
    audio = FakeAudio();
  });

  Future<Api> start(WidgetTester tester, {String? token}) async {
    final api = Api(
      baseUrl: 'http://test',
      client: server.client,
      store: MemoryStore(token),
    );
    await api.restore();
    await tester.pumpWidget(MyApp(api: api, createAudio: () => audio));
    await tester.pumpAndSettle();
    return api;
  }

  // Removes the app so its polling timers stop
  Future<void> stop(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('logging in opens the home screen', (tester) async {
    await start(tester);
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

    expect(find.text('You are me@example.com'), findsOneWidget);
    await stop(tester);
  });

  testWidgets('outgoing call rings, connects, then ends', (tester) async {
    await start(tester, token: 'jwt');
    await tester.enterText(find.byType(TextField), 'bilal@example.com');
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();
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

  testWidgets('an unanswered call shows No answer', (tester) async {
    await start(tester, token: 'jwt');
    await tester.enterText(find.byType(TextField), 'bilal@example.com');
    await tester.tap(find.text('Call'));
    await tester.pumpAndSettle();

    server.status = 'missed';
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('No answer'), findsOneWidget);
    expect(audio.closed, isTrue);
    await stop(tester);
  });

  testWidgets('incoming call can be accepted', (tester) async {
    server.incoming = true;
    await start(tester, token: 'jwt');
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

  testWidgets('incoming call can be declined', (tester) async {
    server.incoming = true;
    await start(tester, token: 'jwt');
    server.incoming = false;
    await tester.tap(find.text('Decline'));
    await tester.pumpAndSettle();
    expect(server.requests, contains('POST /api/calls/call1/decline'));
    expect(audio.connected, isFalse);
    await stop(tester);
  });
}
