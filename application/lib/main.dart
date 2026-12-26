import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'call_audio.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MyApp(api: Api()..restore(), createAudio: LiveKitAudio.new));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, required this.api, required this.createAudio});

  final Api api;
  final CallAudio Function() createAudio;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigator = GlobalKey<NavigatorState>();
  late bool _signedIn = widget.api.signedIn;

  @override
  void initState() {
    super.initState();
    widget.api.addListener(_onSessionChange);
  }

  @override
  void dispose() {
    widget.api.removeListener(_onSessionChange);
    super.dispose();
  }

  void _onSessionChange() {
    if (widget.api.signedIn == _signedIn) return;
    setState(() => _signedIn = widget.api.signedIn);
    // Close settings or call screens left over from the old session
    _navigator.currentState?.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voice Call',
      navigatorKey: _navigator,
      theme: ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple)),
      home: _signedIn
          ? HomeScreen(api: widget.api, createAudio: widget.createAudio)
          : AuthScreen(api: widget.api),
    );
  }
}
