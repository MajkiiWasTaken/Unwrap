import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';
import 'package:unwrap/features/catalog/link_import_dialog.dart';
import 'package:unwrap/features/favorites/favorites_api.dart';
import 'package:unwrap/features/wishes/wish_list_filters.dart';

void main() {
  test('saved products round-trip and remain country-specific', () {
    const offer = LiveOffer(
      id: '1',
      title: 'Book',
      merchant: 'Bookshop',
      brand: null,
      price: null,
      priceMinor: 25000,
      currency: 'CZK',
      imageUrl: '',
      productUrl: 'https://example.com/book',
      delivery: 'in_stock',
    );
    final favorites = Favorites.fromJson({
      'products': [
        {
          'id': '1',
          'country': 'cz',
          'offer': offer.toJson(),
          'latest_price_minor': 20000,
          'latest_currency': 'CZK',
        },
      ],
      'merchants': [
        {'id': '2', 'country': 'cz', 'merchant': 'Bookshop'},
      ],
    });
    expect(favorites.product(offer, 'cz')?.offer.priceMinor, 25000);
    expect(favorites.product(offer, 'cz')?.priceDropped, isTrue);
    expect(favorites.product(offer, 'sk'), isNull);
    expect(favorites.merchant(' BOOKSHOP ', 'cz')?.id, '2');
    expect(favorites.merchant('Bookshop', 'sk'), isNull);
  });

  test('clipboard accepts valid HTTPS links and rejects unsupported links', () {
    expect(
      extractProductLink('Book: https://example.com/book\nThanks'),
      'https://example.com/book',
    );
    expect(extractProductLink('http://example.com'), isNull);
    expect(extractProductLink('https://user@example.com'), isNull);
    expect(extractProductLink('https://example.com:8080'), isNull);
    expect(extractProductLink('not a link'), isNull);
  });

  test('filter and sort wishes without comparing different currencies', () {
    final wishes = <Map<String, dynamic>>[
      {'title': 'A book', 'price_minor': 300, 'currency': 'EUR'},
      {'title': 'B book', 'price_minor': 100, 'currency': 'CZK'},
      {
        'title': 'C book',
        'price_minor': 200,
        'currency': 'CZK',
        'event_id': 'birthday',
      },
      {'title': 'Unknown'},
    ];

    expect(filterWishes(wishes, query: 'BOOK').length, 3);
    expect(
      filterWishes(wishes, occasion: 'birthday').single['title'],
      'C book',
    );
    expect(
      filterWishes(
        wishes,
        sort: WishSort.priceDescending,
      ).map((wish) => wish['title']),
      ['C book', 'B book', 'A book', 'Unknown'],
    );
    expect(wishes.first['title'], 'A book');
  });
}
