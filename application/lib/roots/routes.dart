import 'package:material_ui/material_ui.dart';

import '../modules/auth/screens/login_screen.dart';
import '../modules/call/models/call.dart';
import '../modules/call/screens/call_screen.dart';
import '../modules/home/screens/home_screen.dart';
import '../modules/notes/screens/notes_screen.dart';
import '../modules/settings/screens/settings_screen.dart';
import '../modules/splashandonboarding/splash_screen.dart';

class AppRoutes {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static const splash = '/';
  static const login = '/login';
  static const signup = '/signup';
  static const home = '/home';
  static const settings = '/settings';
  static const notes = '/notes';
  static const outgoingCall = '/call/outgoing';
  static const incomingCall = '/call/incoming';

  static Route<dynamic> generate(RouteSettings s) {
    final args = s.arguments;
    final Widget page = switch (s.name) {
      splash => const SplashScreen(),
      login => const LoginScreen(),
      signup => const LoginScreen(signUp: true),
      home => const HomeScreen(),
      settings => const SettingsScreen(),
      notes => const NotesScreen(),
      outgoingCall => CallScreen.outgoing(email: args as String),
      incomingCall => CallScreen.incoming(call: args as Call),
      _ => const SplashScreen(),
    };
    return MaterialPageRoute(builder: (_) => page, settings: s);
  }
}
