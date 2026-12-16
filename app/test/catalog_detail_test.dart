import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/catalog/catalog_api.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';
import 'package:unwrap/features/catalog/catalog_offer_ui.dart';
import 'package:unwrap/features/catalog/catalog_related.dart';
import 'package:unwrap/features/catalog/product_detail_screen.dart';
import 'package:unwrap/l10n/app_localizations.dart';

LiveOffer offer(String id, {String? url, String? title}) {
  return LiveOffer(
    id: id,
    title: title ?? 'Product $id',
    merchant: 'Store $id',
    brand: null,
    price: null,
    priceMinor: 129900,
    currency: 'CZK',
    imageUrl: '',
    productUrl: url ?? 'https://example.test/$id',
    delivery: 'InStock',
  );
}

class RelatedApi extends LiveCatalogApi {
  int requests = 0;

  @override
  Future<LiveCatalogPage> search({
    required String query,
    required String country,
    required String token,
    int page = 0,
  }) async {
    requests++;
    return LiveCatalogPage([offer('one'), offer('two')], false);
  }
}

void main() {
  test(
    'related results exclude selected and duplicate offers and stay bounded',
    () {
      final selected = offer('one');
      final results = relatedOffers(selected, [
        selected,
        offer('duplicate', url: selected.productUrl),
        offer('two'),
        offer('two'),
        offer('three'),
        offer('four'),
        offer('five'),
        offer('six'),
      ]);
      expect(results.map((item) => item.id), ['two', 'three', 'four', 'five']);
    },
  );

  test('related query respects API character limit', () {
    final selected = offer('one', title: List.filled(200, 'á').join());
    expect(relatedOfferQuery(selected).runes.length, 160);
  });

  test('offer display keeps currency and rejects unsafe link schemes', () {
    expect(offerPrice(offer('one'), 'en'), isNotNull);
    expect(validOfferLink('file:///etc/passwd'), isFalse);
    expect(validOfferLink('https://user@example.test/item'), isFalse);
    expect(validOfferLink('https://example.test/item'), isTrue);
  });

  testWidgets(
    'related detail requests are explicit and select the correct wish',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const account = AuthSession('token', 'Test', 'test@example.test');
      authSession.value = account;
      addTearDown(() => authSession.value = null);
      final api = RelatedApi();
      LiveOffer? selected;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await Navigator.push<LiveOffer>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProductDetailScreen(
                        offer: offer('one'),
                        api: api,
                        country: 'cz',
                        accountToken: account.token,
                      ),
                    ),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Product one'), findsOneWidget);
      expect(api.requests, 0);

      await tester.ensureVisible(find.text('Find offers'));
      await tester.tap(find.text('Find offers'));
      await tester.pumpAndSettle();
      expect(api.requests, 1);
      await tester.ensureVisible(find.text('Product two'));
      await tester.tap(find.text('Product two'));
      await tester.pumpAndSettle();
      expect(find.text('Store two'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final addLabel = AppLocalizations.of(
        tester.element(find.byType(ProductDetailScreen)),
      )!.catalogAdd;
      await tester.tap(find.text(addLabel));
      await tester.pumpAndSettle();
      expect(selected?.id, 'two');
    },
  );
}
