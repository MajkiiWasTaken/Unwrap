import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import '../../l10n/app_localizations.dart';
import '../auth/auth_session.dart';

/// Resize and re-encode selected images, without retaining their metadata.
Uint8List preparePhoto(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw StateError('Unsupported image');
  final oriented = img.bakeOrientation(decoded);
  final resized = oriented.width > 1600 || oriented.height > 1600
      ? img.copyResize(
          oriented,
          width: oriented.width >= oriented.height ? 1600 : null,
          height: oriented.height > oriented.width ? 1600 : null,
        )
      : oriented;
  final clean = img.Image(
    width: resized.width,
    height: resized.height,
    numChannels: 3,
  );
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(clean, resized);
  final result = img.encodeJpg(clean, quality: 82);
  if (result.length > 2000000) throw StateError('Image too large');
  return result;
}

/// Fetch a photo through the authenticated API rather than a public URL.
class ServerPhoto extends StatefulWidget {
  const ServerPhoto({super.key, required this.id, required this.headers});
  final String id;
  final Map<String, String> headers;

  @override
  State<ServerPhoto> createState() => _ServerPhotoState();
}

class _ServerPhotoState extends State<ServerPhoto> {
  late final Future<Uint8List> _bytes = _loadPhoto();

  Future<Uint8List> _loadPhoto() async {
    final response = await http
        .get(
          Uri.parse('$apiBase/api/v1/wishes/${widget.id}/photo'),
          headers: widget.headers,
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw StateError('Photo unavailable');
    return response.bodyBytes;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
    future: _bytes,
    builder: (context, snapshot) {
      if (snapshot.hasError)
        return Center(
          child: Text(AppLocalizations.of(context)!.wishPhotoError),
        );
      if (!snapshot.hasData)
        return const Center(child: CircularProgressIndicator());
      return Image.memory(
        snapshot.data!,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) =>
            Center(child: Text(AppLocalizations.of(context)!.wishPhotoError)),
      );
    },
  );
}

/// Server-side URL validation also checks DNS and redirect destinations.
bool isCatalogImage(String url) {
  final uri = Uri.tryParse(url);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.userInfo.isEmpty &&
      uri.port == 443 &&
      uri.host.contains('.') &&
      url.length <= 2048;
}

class CatalogPhoto extends StatelessWidget {
  const CatalogPhoto({super.key, required this.url, this.thumbnailWidth});

  final String url;
  final int? thumbnailWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final placeholder = Center(
      child: Icon(
        Icons.card_giftcard_outlined,
        color: theme.colorScheme.primary,
        size: 32,
      ),
    );

    final account = authSession.value;
    if (account == null || !isCatalogImage(url)) {
      return placeholder;
    }

    // Only our server receives the account token. It fetches the image
    // without forwarding any user headers or accessing private networks.
    final imageUri = Uri.parse(
      '$apiBase/api/v1/catalog/image',
    ).replace(queryParameters: {'url': url});

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(
        imageUri.toString(),
        headers: {'Authorization': 'Bearer ${account.token}'},
        cacheWidth: thumbnailWidth,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => placeholder,
      ),
    );
  }
}
