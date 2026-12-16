import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';
import 'package:unwrap/features/wishes/wish_photo.dart';

void main() {
  test('Live offers retain their exact image, merchant link and price', () {
    final offer = LiveOffer.fromJson({
      'id': 'example',
      'title': 'Example headphones',
      'merchant': 'Example store',
      'brand': null,
      'price': '1 299 Kč',
      'price_minor': 129900,
      'currency': 'CZK',
      'image_url': 'https://encrypted-tbn0.gstatic.com/shopping?q=x',
      'product_url': 'https://example.test/headphones',
      'delivery': null,
    });

    final draft = offer.toWishDraft('EUR');
    expect(draft['price_minor'], 129900);
    expect(draft['currency'], 'CZK');
    expect(draft['product_url'], offer.productUrl);
    expect(draft['image_url'], offer.imageUrl);
    expect(isCatalogImage(offer.imageUrl), isTrue);
    expect(isCatalogImage('http://example.test/x'), isFalse);
  });
  test('unsupported currency cannot be mislabeled as a supported price', () {
    final offer = LiveOffer(
      id: 'foreign',
      title: 'Foreign product',
      merchant: 'Shop',
      brand: null,
      price: '100 PLN',
      priceMinor: 10000,
      currency: 'PLN',
      imageUrl: '',
      productUrl: 'https://example.test/foreign',
      delivery: null,
    );
    final draft = offer.toWishDraft('CZK');
    expect(draft['currency'], 'CZK');
    expect(draft['price_minor'], isNull);
  });
}
