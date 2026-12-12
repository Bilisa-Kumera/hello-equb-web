import 'package:dio/dio.dart';

/// The most specific reason available for a failed API call.
String apiErrorMessage(Object error) {
  if (error is! DioError) return error.toString();

  final response = error.response;
  final data = response?.data;
  if (data is Map) {
    for (final key in const ['message', 'errorMsg', 'msg', 'error']) {
      final value = data[key];
      final text = value is List
          ? value.join(', ')
          : value is String
              ? value
              : value is Map
                  ? value['message']?.toString()
                  : null;
      if (text != null && text.trim().isNotEmpty) return text.trim();
    }
  }
  if (response != null) {
    return 'Server error ${response.statusCode} ${response.statusMessage ?? ''}'
        .trim();
  }
  return error.message ?? error.error?.toString() ?? 'Network error';
}
