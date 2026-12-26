import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../roots/routes.dart';
import '../../utils/theme/theme_provider.dart';
import '../auth/providers/auth_provider.dart';

/// Loads what was saved on the phone, then opens home or login.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await ref.read(themeProvider.notifier).restore();
    final signedIn = await ref.read(authProvider).isSignedIn();
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacementNamed(signedIn ? AppRoutes.home : AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
