import 'package:dio/dio.dart';
import 'package:helloequb/utils/secure_storage.dart';

/// Request options carrying the signed-in user's bearer token.
Future<Options> authOptions() async {
  final token = await SecureStorageHelper.getAccessToken() ?? '';
  return Options(
    headers: {if (token.isNotEmpty) 'Authorization': 'Bearer $token'},
  );
}
