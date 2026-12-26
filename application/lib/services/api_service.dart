import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../constants/app_keys.dart';
import '../utils/logger.dart';
import '../utils/session_mannager.dart';
import 'network_exceptions.dart';
import 'sharedpreferences_service.dart';

class ApiService {
  static final Dio dio =
      Dio(
          BaseOptions(
            baseUrl: ApiConstants.baseUrl,
            connectTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 30),
            headers: {
              "Accept": "application/json",
              "Content-Type": "application/json",
            },
          ),
        )
        ..interceptors.add(
          InterceptorsWrapper(
            onRequest: (options, handler) async {
              final prefs = await SharedPreferencesService.getInstance();
              final token = prefs.getString(AppKeys.token);
              if (token != null && token.isNotEmpty) {
                options.headers['Authorization'] = 'Bearer $token';
              }
              handler.next(options);
            },
            onResponse: (response, handler) {
              _log(response.requestOptions, response: response);
              // Every answer is a JSON object.
              if (response.data is Map) return handler.next(response);
              handler.reject(
                NetworkException(
                  'Unexpected response from the server',
                  requestOptions: response.requestOptions,
                  response: response,
                ),
              );
            },
            onError: (e, handler) async {
              final options = e.requestOptions;
              _log(options, response: e.response, error: e);
              try {
                if (_isSessionDead(e)) {
                  await SessionManager.forceLogout();
                } else if (_canRetry(e)) {
                  options.extra['retried'] = true;
                  return handler.resolve(await dio.fetch(options));
                }
              } on DioException catch (retryError) {
                return handler.next(NetworkException.from(retryError));
              }
              handler.next(NetworkException.from(e));
            },
          ),
        );

  static void _log(
    RequestOptions options, {
    Response<dynamic>? response,
    DioException? error,
  }) => logApi(
    method: options.method,
    url: options.uri,
    request: options.data,
    status: response?.statusCode,
    response: response?.data,
    // Says why there was no response, such as no internet
    error: error == null ? null : error.error ?? error.message,
  );

  /// A 401 on a signed-in request means the token is no longer accepted. A 401
  /// from the sign-in endpoints themselves is a real answer.
  static bool _isSessionDead(DioException e) =>
      e.response?.statusCode == 401 &&
      e.requestOptions.headers.containsKey('Authorization') &&
      !e.requestOptions.path.startsWith('/auth/');

  /// Only reads are repeated after a timeout. Repeating a call request could
  /// ring someone twice.
  static bool _canRetry(DioException e) =>
      e.requestOptions.method == 'GET' &&
      e.requestOptions.extra['retried'] != true &&
      (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout);

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferencesService.getInstance();
    await prefs.setString(AppKeys.token, token);
  }
}
