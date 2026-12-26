import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/api_constants.dart';
import '../../../services/api_service.dart';
import '../models/assistant_settings.dart';

class SettingsRepository {
  Future<AssistantSettings> load() async {
    final response = await ApiService.dio.get(ApiConstants.settings);
    return AssistantSettings.fromJson(response.data['settings']);
  }

  Future<void> save(Map<String, dynamic> changes) =>
      ApiService.dio.patch(ApiConstants.settings, data: changes);
}

final settingsProvider = Provider((ref) => SettingsRepository());
