import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../constants/api_constants.dart';
import '../../../constants/app_keys.dart';
import '../../../services/api_service.dart';
import '../../../services/sharedpreferences_service.dart';

class AuthRepository {
  Future<bool> isSignedIn() async {
    final prefs = await SharedPreferencesService.getInstance();
    return prefs.getString(AppKeys.token)?.isNotEmpty ?? false;
  }

  Future<void> login(String email, String password) =>
      _signIn(ApiConstants.login, {'email': email, 'password': password});

  Future<void> register(String name, String email, String password) => _signIn(
    ApiConstants.register,
    {'name': name, 'email': email, 'password': password},
  );

  Future<String> myEmail() async {
    final response = await ApiService.dio.get(ApiConstants.me);
    return response.data['user']['email'] as String;
  }

  Future<void> _signIn(String path, Map<String, dynamic> data) async {
    final response = await ApiService.dio.post(path, data: data);
    await ApiService.saveToken(response.data['token'] as String);
  }
}

final authProvider = Provider((ref) => AuthRepository());
