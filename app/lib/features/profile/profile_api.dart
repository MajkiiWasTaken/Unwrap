import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../auth/auth_session.dart';

/// Resize to a square JPEG and discard metadata before uploading.
Uint8List prepareAvatar(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('Invalid photo');
  final oriented = img.bakeOrientation(decoded);
  final cropped = img.copyResizeCropSquare(oriented, size: 384);
  final flattened = img.Image(width: 384, height: 384, numChannels: 3);
  img.fill(flattened, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(flattened, cropped);
  final encoded = img.encodeJpg(flattened, quality: 85);
  if (encoded.length > 512 * 1024) throw StateError('Avatar too large');
  return encoded;
}

class ProfileApi {
  Future<AuthSession> update(
    AuthSession account, {
    required String name,
    required String bio,
    String? birthday,
  }) async {
    final response = await http
        .put(
          Uri.parse('$apiBase/api/v1/profile'),
          headers: {
            'Authorization': 'Bearer ${account.token}',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'display_name': name,
            'bio': bio,
            if (birthday != null) 'birthday': birthday,
          }),
        )
        .timeout(const Duration(seconds: 15));
    return _result(account, response);
  }

  Future<AuthSession> uploadAvatar(AuthSession account, Uint8List bytes) async {
    final response = await http
        .put(
          Uri.parse('$apiBase/api/v1/profile/avatar'),
          headers: {
            'Authorization': 'Bearer ${account.token}',
            'Content-Type': 'image/jpeg',
          },
          body: bytes,
        )
        .timeout(const Duration(seconds: 30));
    return _result(account, response);
  }

  Future<AuthSession> removeAvatar(AuthSession account) async {
    final response = await http
        .delete(
          Uri.parse('$apiBase/api/v1/profile/avatar'),
          headers: {'Authorization': 'Bearer ${account.token}'},
        )
        .timeout(const Duration(seconds: 15));
    return _result(account, response);
  }

  AuthSession _result(AuthSession account, http.Response response) {
    if (response.statusCode != 200) {
      throw StateError('Profile update failed');
    }
    return AuthSession.fromUser(
      account.token,
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}
