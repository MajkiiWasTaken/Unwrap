import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/catalog/catalog_availability.dart';

void main() {
  test('normalizes structured availability in URL or short form', () {
    expect(catalogAvailability('InStock'), CatalogAvailability.inStock);
    expect(
      catalogAvailability('https://schema.org/InStock'),
      CatalogAvailability.inStock,
    );
    expect(catalogAvailability('in_stock'), CatalogAvailability.inStock);
    expect(catalogAvailability('Skladem'), CatalogAvailability.inStock);
    expect(catalogAvailability('OutOfStock'), CatalogAvailability.outOfStock);
    expect(catalogAvailability('SoldOut'), CatalogAvailability.outOfStock);
    expect(catalogAvailability('PreOrder'), CatalogAvailability.preOrder);
    expect(
      catalogAvailability('LimitedAvailability'),
      CatalogAvailability.limited,
    );
    expect(catalogAvailability('InStoreOnly'), CatalogAvailability.inStoreOnly);
  });

  test('unknown delivery values do not imply stock availability', () {
    expect(catalogAvailability(null), CatalogAvailability.unknown);
    expect(catalogAvailability(''), CatalogAvailability.unknown);
    expect(catalogAvailability('0'), CatalogAvailability.unknown);
    expect(catalogAvailability('7'), CatalogAvailability.unknown);
    expect(catalogAvailability('unknown'), CatalogAvailability.unknown);
  });
}
