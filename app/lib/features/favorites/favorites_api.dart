import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_session.dart';
import '../catalog/catalog_models.dart';

class FavoriteProduct {
  const FavoriteProduct({
    required this.id,
    required this.country,
    required this.offer,
    this.latestPriceMinor,
    this.latestCurrency,
    this.latestObservedAt,
  });

  factory FavoriteProduct.fromJson(Map<String, dynamic> json) {
    return FavoriteProduct(
      id: json['id'] as String,
      country: json['country'] as String,
      offer: LiveOffer.fromJson(json['offer'] as Map<String, dynamic>),
      latestPriceMinor: json['latest_price_minor'] as int?,
      latestCurrency: json['latest_currency'] as String?,
      latestObservedAt: DateTime.tryParse(
        json['latest_observed_at'] as String? ?? '',
      ),
    );
  }

  final String id;
  final String country;
  final LiveOffer offer;
  final int? latestPriceMinor;
  final String? latestCurrency;
  final DateTime? latestObservedAt;

  bool get priceDropped =>
      latestPriceMinor != null &&
      offer.priceMinor != null &&
      latestCurrency == offer.currency &&
      latestPriceMinor! < offer.priceMinor!;
}

class FavoritePricePoint {
  const FavoritePricePoint(this.priceMinor, this.currency, this.observedAt);

  factory FavoritePricePoint.fromJson(Map<String, dynamic> json) {
    return FavoritePricePoint(
      json['price_minor'] as int,
      json['currency'] as String,
      DateTime.parse(json['observed_at'] as String),
    );
  }

  final int priceMinor;
  final String currency;
  final DateTime observedAt;
}

class FavoriteMerchant {
  const FavoriteMerchant({
    required this.id,
    required this.country,
    required this.merchant,
  });

  factory FavoriteMerchant.fromJson(Map<String, dynamic> json) {
    return FavoriteMerchant(
      id: json['id'] as String,
      country: json['country'] as String,
      merchant: json['merchant'] as String,
    );
  }

  final String id;
  final String country;
  final String merchant;
}

class Favorites {
  const Favorites({required this.products, required this.merchants});

  factory Favorites.fromJson(Map<String, dynamic> json) {
    return Favorites(
      products: (json['products'] as List)
          .map((item) => FavoriteProduct.fromJson(item as Map<String, dynamic>))
          .toList(),
      merchants: (json['merchants'] as List)
          .map(
            (item) => FavoriteMerchant.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final List<FavoriteProduct> products;
  final List<FavoriteMerchant> merchants;

  FavoriteProduct? product(LiveOffer offer, String country) {
    for (final item in products) {
      if (item.country == country &&
          item.offer.productUrl == offer.productUrl) {
        return item;
      }
    }
    return null;
  }

  FavoriteMerchant? merchant(String name, String country) {
    for (final item in merchants) {
      if (item.country == country &&
          item.merchant.trim().toLowerCase() == name.trim().toLowerCase()) {
        return item;
      }
    }
    return null;
  }
}

class FavoritesException implements Exception {
  const FavoritesException(this.code);
  final String code;
}

class FavoritesApi {
  Map<String, String> _headers(AuthSession account) => {
    'Authorization': 'Bearer ${account.token}',
    'Content-Type': 'application/json',
  };

  Future<Favorites> list(AuthSession account) async {
    final response = await http
        .get(Uri.parse('$apiBase/api/v1/favorites'), headers: _headers(account))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw const FavoritesException('server');
    return Favorites.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<List<FavoritePricePoint>> history(
    AuthSession account,
    String id,
  ) async {
    final path = 'favorites/products/${Uri.encodeComponent(id)}/history';
    final response = await http
        .get(Uri.parse('$apiBase/api/v1/$path'), headers: _headers(account))
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) throw const FavoritesException('server');
    return (jsonDecode(response.body) as List)
        .map(
          (item) => FavoritePricePoint.fromJson(item as Map<String, dynamic>),
        )
        .toList();
  }

  Future<void> _mutate(
    AuthSession account,
    String method,
    String path, {
    Object? data,
  }) async {
    final request = http.Request(
      method,
      Uri.parse('$apiBase/api/v1/favorites/$path'),
    )..headers.addAll(_headers(account));
    if (data != null) request.body = jsonEncode(data);
    final response = await request.send().timeout(const Duration(seconds: 10));
    await response.stream.drain<void>().timeout(const Duration(seconds: 10));
    if (response.statusCode != 204) {
      throw FavoritesException(response.statusCode == 409 ? 'limit' : 'server');
    }
  }

  Future<void> saveProduct(
    AuthSession account,
    LiveOffer offer,
    String country,
  ) {
    return _mutate(
      account,
      'PUT',
      'products',
      data: {'country': country, 'offer': offer.toJson()},
    );
  }

  Future<void> saveMerchant(
    AuthSession account,
    String merchant,
    String country,
  ) {
    return _mutate(
      account,
      'PUT',
      'merchants',
      data: {'country': country, 'merchant': merchant},
    );
  }

  Future<void> removeProduct(AuthSession account, String id) {
    return _mutate(account, 'DELETE', 'products/${Uri.encodeComponent(id)}');
  }

  Future<void> removeMerchant(AuthSession account, String id) {
    return _mutate(account, 'DELETE', 'merchants/${Uri.encodeComponent(id)}');
  }
}
