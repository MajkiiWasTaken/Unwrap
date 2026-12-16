import 'package:flutter/material.dart';

import '../auth/auth_session.dart';

/// Avatars are fetched through authenticated, family-scoped endpoints.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.name,
    required this.token,
    this.userId,
    this.version,
    this.size = 50,
  });

  final String name;
  final String token;
  final String? userId;
  final String? version;
  final double size;

  @override
  Widget build(BuildContext context) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);
    final initials = words
        .take(2)
        .map((word) => String.fromCharCodes(word.runes.take(1)))
        .join()
        .toUpperCase();
    final theme = Theme.of(context);
    final placeholder = Center(
      child: Text(
        initials.isEmpty ? '?' : initials,
        style: TextStyle(
          fontSize: size * 0.32,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );

    final id = userId;
    final avatarVersion = version;
    final Widget content;
    if (id == null || avatarVersion == null) {
      content = placeholder;
    } else {
      final uri = Uri.parse(
        '$apiBase/api/v1/profile/${Uri.encodeComponent(id)}/avatar',
      ).replace(queryParameters: {'v': avatarVersion});
      content = Image.network(
        uri.toString(),
        headers: {'Authorization': 'Bearer $token'},
        fit: BoxFit.cover,
        cacheWidth: (size * 3).round(),
        errorBuilder: (_, _, _) => placeholder,
      );
    }

    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: theme.colorScheme.primaryContainer,
        child: content,
      ),
    );
  }
}
