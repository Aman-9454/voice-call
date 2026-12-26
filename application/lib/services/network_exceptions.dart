import 'package:dio/dio.dart';

/// A failed API call, with text that is safe to show the user. Every Dio
/// failure reaches the app as one of these.
class NetworkException extends DioException {
  final int? status;

  NetworkException(
    String message, {
    this.status,
    required super.requestOptions,
    super.response,
    super.type,
  }) : super(message: message);

  @override
  String get message => super.message!;

  factory NetworkException.from(DioException error) {
    if (error is NetworkException) return error;
    var message = NetworkExceptions.getErrorMessage(error);
    // The backend answers `{error}`, plus `details` when a field is invalid.
    final body = error.response?.data;
    if (body is Map && body['error'] is String) {
      message = body['error'] as String;
      final details = body['details'];
      if (details is List && details.isNotEmpty) {
        final first = details.first;
        if (first is Map) message = '${first['field']}: ${first['message']}';
      }
    }
    return NetworkException(
      message,
      status: error.response?.statusCode,
      requestOptions: error.requestOptions,
      response: error.response,
      type: error.type,
    );
  }

  @override
  String toString() => message;
}

class NetworkExceptions {
  static String getErrorMessage(DioException error) {
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return "Connection timeout, please try again.";
    } else if (error.type == DioExceptionType.connectionError) {
      // Also covers a server that is down or, on web, one that blocks this origin.
      return "Could not reach the server. Check your connection and try again.";
    } else if (error.type == DioExceptionType.badResponse) {
      final statusCode = error.response?.statusCode ?? 0;
      switch (statusCode) {
        case 400:
          return "Bad Request";
        case 401:
          return "Unauthorized, please login again";
        case 403:
          return "Forbidden request";
        case 404:
          return "Not Found";
        case 429:
          return "Too many requests, please wait a moment";
        case 500:
          return "Internal Server Error";
        default:
          return "Server error: $statusCode";
      }
    } else if (error.type == DioExceptionType.cancel) {
      return "Request was cancelled";
    } else {
      return "Unexpected error occurred";
    }
  }
}
