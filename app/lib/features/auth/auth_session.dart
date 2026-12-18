import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/settings/api_config.dart';

export '../../core/settings/api_config.dart' show apiBase;

class AuthSession {
  const AuthSession(
    this.token,
    this.name,
    this.email, {
    this.userId,
    this.bio = '',
    this.avatarVersion,
    this.birthday,
    this.emailVerified = false,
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
      emailVerified: user['email_verified'] == true,
    );
  }

  final String token;
  final String name;
  final String email;
  final String? userId;
  final String bio;
  final String? avatarVersion;
  final String? birthday;
  final bool emailVerified;

  AuthSession withVerifiedEmail() => AuthSession(
    token,
    name,
    email,
    userId: userId,
    bio: bio,
    avatarVersion: avatarVersion,
    birthday: birthday,
    emailVerified: true,
  );
}

final authSession = ValueNotifier<AuthSession?>(null);
final sessionRestoreFailed = ValueNotifier<bool>(false);
const _storage = FlutterSecureStorage();
final _sessionKey = 'unwrap.session.$apiBase';
bool _restoring = false;
int _generation = 0;

/// Persist only the token in the system secure store, never the password.
Future<void> saveSession(AuthSession session) async {
  _generation++;
  if (kIsWeb) {
    // The browser stores the real credential in a Secure HttpOnly cookie.
    if (!session.token.startsWith('web.')) {
      throw StateError('Expected a browser session');
    }
  } else {
    await _storage.write(key: _sessionKey, value: session.token);
  }
  _clearImageCache();
  authSession.value = session;
  sessionRestoreFailed.value = false;
}

/// Verify the saved token with the server; transient failures retain it.
Future<void> restoreSession() async {
  if (_restoring || authSession.value != null) return;
  _restoring = true;
  final generation = _generation;
  try {
    if (kIsWeb) {
      final response = await http
          .post(
            Uri.parse('$apiBase/api/v1/auth/web-session'),
            headers: {'X-Unwrap-Web': '1'},
          )
          .timeout(const Duration(seconds: 5));
      if (generation != _generation) return;
      if (response.statusCode == 401) {
        sessionRestoreFailed.value = false;
        return;
      }
      if (response.statusCode != 200) {
        throw StateError('Browser session unavailable');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final token = data['token'] as String;
      if (!token.startsWith('web.')) {
        throw StateError('Invalid browser session');
      }
      authSession.value = AuthSession.fromUser(
        token,
        data['user'] as Map<String, dynamic>,
      );
      sessionRestoreFailed.value = false;
      return;
    }
    final token = await _storage
        .read(key: _sessionKey)
        .timeout(const Duration(seconds: 4));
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
      await _storage
          .delete(key: _sessionKey)
          .timeout(const Duration(seconds: 4));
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
  if (!kIsWeb) await _storage.delete(key: _sessionKey);
  _clearImageCache();
  authSession.value = null;
  sessionRestoreFailed.value = false;
}

// Do not retain decoded private profile or wish images across accounts.
void _clearImageCache() {
  PaintingBinding.instance.imageCache.clear();
  PaintingBinding.instance.imageCache.clearLiveImages();
}

class DeleteAccountException implements Exception {
  const DeleteAccountException(this.status);
  final int status;
}

/// Keep the session until the server confirms the irreversible operation.
Future<void> deleteAccount({
  required AuthSession account,
  required String password,
  required Map<String, String> successors,
}) async {
  if (authSession.value?.token != account.token) {
    throw const DeleteAccountException(401);
  }
  final response = await http
      .post(
        Uri.parse('$apiBase/api/v1/auth/delete-account'),
        headers: {
          'Authorization': 'Bearer ${account.token}',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'password': password, 'successors': successors}),
      )
      .timeout(const Duration(seconds: 30));
  if (response.statusCode != 204) {
    throw DeleteAccountException(response.statusCode);
  }

  if (authSession.value?.token == account.token) {
    _generation++;
    // Server-side deletion has already invalidated every session.
    _clearImageCache();
    authSession.value = null;
    sessionRestoreFailed.value = false;
    try {
      if (!kIsWeb) {
        await _storage
            .delete(key: _sessionKey)
            .timeout(const Duration(seconds: 4));
      }
    } catch (_) {
      // A stale local token will be rejected by the server on the next launch.
    }
  }
  // Remove only this account's local search history, not guest wishes.
  final id = account.userId;
  if (id != null) {
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove('unwrap.catalog.history.$id');
    } catch (_) {}
  }
}
