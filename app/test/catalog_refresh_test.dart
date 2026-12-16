import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';
import 'package:unwrap/features/catalog/catalog_refresh.dart';

LiveOffer offer(String id, {int price = 100}) => LiveOffer(
  id: id,
  title: 'Product $id',
  merchant: 'Shop',
  brand: null,
  price: null,
  priceMinor: price,
  currency: 'CZK',
  imageUrl: '',
  productUrl: 'https://example.test/$id',
  delivery: null,
);

void main() {
  test('refresh preserves visible card order and updates prices', () {
    final result = refreshCatalogOffers(
      existing: [offer('a'), offer('b')],
      incoming: [offer('c'), offer('b', price: 250), offer('a')],
      preserveOrder: true,
      refreshedAllLoadedPages: true,
    );
    expect(result.map((item) => item.id), ['a', 'b', 'c']);
    expect(result[1].priceMinor, 250);
  });

  test('refresh at top applies new ranking and removes stale results', () {
    final result = refreshCatalogOffers(
      existing: [offer('a'), offer('b')],
      incoming: [offer('c'), offer('b')],
      preserveOrder: false,
      refreshedAllLoadedPages: true,
    );
    expect(result.map((item) => item.id), ['c', 'b']);
  });

  test('a partial refresh keeps pages outside the refreshed window', () {
    final result = refreshCatalogOffers(
      existing: [offer('a'), offer('b'), offer('c')],
      incoming: [offer('b', price: 200), offer('d')],
      preserveOrder: false,
      refreshedAllLoadedPages: false,
    );
    expect(result.map((item) => item.id), ['b', 'd', 'a', 'c']);
    expect(result.first.priceMinor, 200);
  });

  test('automatic refresh cannot expand the loaded window', () {
    final result = refreshCatalogOffers(
      existing: [offer('a'), offer('b')],
      incoming: [offer('b', price: 250), offer('c'), offer('d')],
      preserveOrder: true,
      refreshedAllLoadedPages: true,
      maxItems: 2,
    );
    expect(result.map((item) => item.id), ['a', 'b']);
    expect(result.last.priceMinor, 250);
  });

  test('overlapping pages never produce duplicate widget keys', () {
    final result = mergeCatalogOffers(
      [offer('a'), offer('b')],
      [offer('b', price: 500), offer('c')],
    );
    expect(result.map((item) => item.id), ['a', 'b', 'c']);
    expect(result[1].priceMinor, 500);
  });
}
