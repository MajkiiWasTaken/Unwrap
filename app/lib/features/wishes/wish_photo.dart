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
