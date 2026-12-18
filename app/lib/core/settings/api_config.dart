import 'package:flutter/foundation.dart';

/// The default is only for local development. A production origin must
/// be explicitly supplied to the build using --dart-define.
const _nativeApiBase = String.fromEnvironment(
  'UNWRAP_API_URL',
  defaultValue: 'http://127.0.0.1:8080',
);

// A browser always talks to its own origin; credentials never cross domains.
final apiBase = kIsWeb ? Uri.base.origin : _nativeApiBase;

bool validReleaseOrigin(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null) return false;
  final host = uri.host.toLowerCase();
  return uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      RegExp(r'^[a-z0-9][a-z0-9.-]*\.[a-z][a-z0-9-]*$').hasMatch(host) &&
      !host.endsWith('.localhost') &&
      !host.endsWith('.local') &&
      !host.endsWith('.internal') &&
      !RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host) &&
      !uri.hasQuery &&
      !uri.hasFragment &&
      uri.path.isEmpty &&
      uri.port == 443;
}
