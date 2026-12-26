import '../constants/app_keys.dart';
import '../roots/routes.dart';
import '../services/sharedpreferences_service.dart';
import '../utils/logger.dart';

class SessionManager {
  static bool _isLoggingOut = false;

  static Future<void> forceLogout() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;

    appLog("🚪 Force logout triggered");

    try {
      final prefs = await SharedPreferencesService.getInstance();
      // The theme choice belongs to the device, not the account.
      await prefs.remove(AppKeys.token);
      AppRoutes.navigatorKey.currentState?.pushNamedAndRemoveUntil(
        AppRoutes.login,
        (_) => false,
      );
    } finally {
      _isLoggingOut = false;
    }
  }
}
