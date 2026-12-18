/// Accept a bare code or the explicit marker in a copied Unwrap invitation.
/// Never guess a code from unrelated text and never follow a pasted URL.
String? parseFamilyInviteCode(String input) {
  final raw = input.trim();
  if (RegExp(r'^[a-zA-Z0-9]{6}$').hasMatch(raw)) {
    return raw.toLowerCase();
  }

  final matches = RegExp(
    r'^Unwrap:[ \t]*([a-zA-Z0-9]{6})[ \t]*$',
    multiLine: true,
    caseSensitive: false,
  ).allMatches(raw.replaceAll('\r\n', '\n')).toList();

  // An ambiguous message must be corrected by the user.
  if (matches.length != 1) return null;
  return matches.single.group(1)!.toLowerCase();
}

/// The expiry comes from the server, not from opening the dialog.
class FamilyInvitation {
  const FamilyInvitation({required this.code, required this.expiresAt});

  factory FamilyInvitation.fromJson(Map<String, dynamic> json) {
    final code = json['code'];
    final expires = json['expires_at'];
    if (code is! String ||
        !RegExp(r'^[a-z0-9]{6}$').hasMatch(code) ||
        expires is! int ||
        expires <= 0) {
      throw const FormatException('Invalid invitation');
    }
    return FamilyInvitation(
      code: code,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        expires * 1000,
        isUtc: true,
      ),
    );
  }

  final String code;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !expiresAt.isAfter(now);
}
