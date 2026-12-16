import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';

void main() {
  test('Product becomes a new editable wish in both languages', () {
    final product = CatalogProduct.fromJson({
      'id': 'sony-wh-ch720n',
      'title_cs': 'Sluchátka WH-CH720N',
      'title_en': 'WH-CH720N headphones',
      'brand': 'Sony',
      'category': 'electronics',
      'product_url': '',
      'price_minor': null,
      'currency': 'CZK',
      'is_demo': true,
    });

    final czech = product.toWishDraft('cs');
    final english = product.toWishDraft('en');

    expect(czech['title'], 'Sony Sluchátka WH-CH720N');
    expect(english['title'], 'Sony WH-CH720N headphones');
    expect(czech['price_minor'], isNull);
    expect(czech['product_url'], isEmpty);

    // Creating a wish must not copy a catalog identifier or reservation.
    expect(czech.containsKey('id'), isFalse);
    expect(czech.containsKey('reservation'), isFalse);
    expect(czech.containsKey('family_id'), isFalse);
  });

  test('Page decodes localized filters', () {
    final page = CatalogPage.fromJson({
      'products': [],
      'categories': [
        {
          'slug': 'electronics',
          'name_cs': 'Elektronika',
          'name_en': 'Electronics',
        },
      ],
      'brands': ['Apple', 'Sony'],
      'has_more': false,
    });

    expect(page.categories.single.name('cs'), 'Elektronika');
    expect(page.categories.single.name('en'), 'Electronics');
    expect(page.brands, ['Apple', 'Sony']);
    expect(page.hasMore, isFalse);
  });
}
