import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sizer/sizer.dart';

import 'constants/app_strings.dart';
import 'roots/routes.dart';
import 'utils/snackbar_util.dart';
import 'utils/theme/theme_provider.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: MyApp()));
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Sizer(
      builder: (context, orientation, screenType) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: AppStrings.appName,
        navigatorKey: AppRoutes.navigatorKey,
        scaffoldMessengerKey: SnackbarUtil.messengerKey,
        theme: ref.watch(appThemeProvider),
        initialRoute: AppRoutes.splash,
        onGenerateRoute: AppRoutes.generate,
      ),
    );
  }
}
