import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/sharedpreferences_service.dart';
import 'app_theme.dart';
import 'palette.dart';

class ThemeNotifier extends Notifier<AppThemeChoice> {
  static const _key = 'app_theme';

  @override
  AppThemeChoice build() => AppThemeChoice.green;

  Future<void> restore() async {
    final prefs = await SharedPreferencesService.getInstance();
    final saved = prefs.getString(_key);
    state = AppThemeChoice.values.asNameMap()[saved] ?? AppThemeChoice.green;
  }

  Future<void> select(AppThemeChoice choice) async {
    state = choice;
    final prefs = await SharedPreferencesService.getInstance();
    await prefs.setString(_key, choice.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, AppThemeChoice>(
  ThemeNotifier.new,
);

final appThemeProvider = Provider<ThemeData>(
  (ref) => AppTheme.of(ref.watch(themeProvider)),
);
