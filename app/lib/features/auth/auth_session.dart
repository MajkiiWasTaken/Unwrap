import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

const apiBase = String.fromEnvironment(
  'UNWRAP_API_URL',
  defaultValue: 'http://127.0.0.1:8080',
);

class AuthSession {
  const AuthSession(
    this.token,
    this.name,
    this.email, {
    this.userId,
    this.bio = '',
    this.avatarVersion,
    this.birthday,
  });

  factory AuthSession.fromUser(String token, Map<String, dynamic> user) {
    return AuthSession(
      token,
      user['display_name'] as String,
      user['email'] as String,
      userId: user['id'] as String?,
      bio: user['bio'] as String? ?? '',
      avatarVersion: user['avatar_version'] as String?,
      birthday: user['birthday'] as String?,
    );
  }

  final String token;
  final String name;
  final String email;
  final String? userId;
  final String bio;
  final String? avatarVersion;
  final String? birthday;
}

final authSession = ValueNotifier<AuthSession?>(null);
final sessionRestoreFailed = ValueNotifier<bool>(false);
const _storage = FlutterSecureStorage();
const _sessionKey = 'unwrap.session.$apiBase';
bool _restoring = false;
int _generation = 0;

/// Persist only the token in the system secure store, never the password.
Future<void> saveSession(AuthSession session) async {
  _generation++;
  await _storage.write(key: _sessionKey, value: session.token);
  authSession.value = session;
  sessionRestoreFailed.value = false;
}

/// Verify the saved token with the server; transient failures retain it.
Future<void> restoreSession() async {
  if (_restoring || authSession.value != null) return;
  _restoring = true;
  final generation = _generation;
  try {
    final token = await _storage.read(key: _sessionKey);
    if (generation != _generation) return;
    if (token == null) {
      sessionRestoreFailed.value = false;
      return;
    }
    final response = await http
        .get(
          Uri.parse('$apiBase/api/v1/me'),
          headers: {'Authorization': 'Bearer $token'},
        )
        .timeout(const Duration(seconds: 5));
    if (generation != _generation) return;
    if (response.statusCode == 401) {
      await _storage.delete(key: _sessionKey);
      sessionRestoreFailed.value = false;
      return;
    }
    if (response.statusCode != 200) {
      throw StateError('Session verification failed');
    }
    final user = jsonDecode(response.body) as Map<String, dynamic>;
    authSession.value = AuthSession.fromUser(token, user);
    sessionRestoreFailed.value = false;
  } catch (_) {
    // Keep the token on transient network or storage errors.
    if (generation == _generation) sessionRestoreFailed.value = true;
  } finally {
    _restoring = false;
  }
}

Future<void> signOut() async {
  final session = authSession.value;
  if (session == null) return;
  final response = await http
      .post(
        Uri.parse('$apiBase/api/v1/auth/logout'),
        headers: {'Authorization': 'Bearer ${session.token}'},
      )
      .timeout(const Duration(seconds: 10));
  if (response.statusCode != 204 && response.statusCode != 401) {
    throw StateError('Logout failed');
  }
  _generation++;
  await _storage.delete(key: _sessionKey);
  authSession.value = null;
  sessionRestoreFailed.value = false;
}
