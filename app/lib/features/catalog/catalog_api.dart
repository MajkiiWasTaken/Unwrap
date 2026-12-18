import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_session.dart';
import 'catalog_models.dart';

// Keep in sync with the server's live catalog page size.
const liveCatalogPageSize = 8;

class CatalogApi {
  Future<CatalogPage> search({
    required String query,
    required String category,
    required String brand,
    required int page,
  }) async {
    final uri = Uri.parse('$apiBase/api/v1/catalog').replace(
      queryParameters: {
        'q': query,
        'category': category,
        'brand': brand,
        'page': '$page',
      },
    );

    final response = await http.get(uri).timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw StateError('Catalog request failed');
    }

    return CatalogPage.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }
}

class LiveCatalogException implements Exception {
  const LiveCatalogException(this.code);

  final String code;
}

class LiveCatalogPage {
  const LiveCatalogPage(this.products, this.hasMore);

  final List<LiveOffer> products;
  final bool hasMore;
}

class LiveCatalogApi {
  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> parameters,
    String token,
  ) async {
    final uri = Uri.parse(
      '$apiBase/api/v1/catalog/$path',
    ).replace(queryParameters: parameters);
    final response = await http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 35));

    final body = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw LiveCatalogException(body['error'] as String? ?? 'server');
    }
    return body;
  }

  Future<LiveCatalogPage> search({
    required String query,
    required String country,
    required String token,
    int page = 0,
  }) async {
    final body = await _get('live', {
      'q': query,
      'country': country,
      'page': '$page',
    }, token);

    final products = (body['products'] as List)
        .map((item) => LiveOffer.fromJson(item as Map<String, dynamic>))
        .toList();

    return LiveCatalogPage(products, body['has_more'] == true);
  }

  Future<LiveCatalogPage> searchMerchant({
    required String merchant,
    required String query,
    required String country,
    required String token,
    int page = 0,
  }) async {
    final uri = Uri.parse('$apiBase/api/v1/favorites/merchant-offers').replace(
      queryParameters: {
        'merchant': merchant,
        'q': query,
        'country': country,
        'page': '$page',
      },
    );
    final response = await http
        .get(uri, headers: {'Authorization': 'Bearer $token'})
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw const LiveCatalogException('server');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return LiveCatalogPage(
      (body['products'] as List)
          .map((item) => LiveOffer.fromJson(item as Map<String, dynamic>))
          .toList(),
      body['has_more'] == true,
    );
  }

  Future<LiveOffer> preview(String url, String token) async {
    final body = await _get('preview', {'url': url}, token);
    return LiveOffer.fromJson(body);
  }
}
