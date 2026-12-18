import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_session.dart';

class EmailRecoveryException implements Exception {
  const EmailRecoveryException(this.status);
  final int status;
}

/// Recovery endpoints never reveal whether a requested email exists.
class EmailRecoveryApi {
  Future<int> _post(
    String path,
    Map<String, String> data, {
    String? token,
    required int expected,
    int? alternate,
  }) async {
    final response = await http
        .post(
          Uri.parse('$apiBase/api/v1/auth/$path'),
          headers: {
            'Content-Type': 'application/json',
            if (token != null) 'Authorization': 'Bearer $token',
          },
          body: jsonEncode(data),
        )
        .timeout(const Duration(seconds: 15));

    if (response.statusCode != expected && response.statusCode != alternate) {
      throw EmailRecoveryException(response.statusCode);
    }
    return response.statusCode;
  }

  /// True means verification was already completed on another device.
  Future<bool> requestVerification(AuthSession account, String language) async {
    return await _post(
          'email/request',
          {'language': language},
          token: account.token,
          expected: 202,
          alternate: 204,
        ) ==
        204;
  }

  Future<void> confirmVerification(AuthSession account, String code) async {
    await _post(
      'email/confirm',
      {'code': code},
      token: account.token,
      expected: 204,
    );
  }

  Future<void> requestReset(String email, String language) async {
    await _post('password/request', {
      'email': email,
      'language': language,
    }, expected: 202);
  }

  Future<void> resetPassword(String email, String code, String password) async {
    await _post('password/reset', {
      'email': email,
      'code': code,
      'password': password,
    }, expected: 204);
  }
}

bool validRecoveryCode(String code) =>
    RegExp(r'^[0-9]{8}$').hasMatch(code.trim());

bool validRecoveryPassword(String password) =>
    password.runes.length >= 6 && utf8.encode(password).length <= 1024;
