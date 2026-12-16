import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/catalog/catalog_api.dart';
import 'package:unwrap/features/catalog/catalog_models.dart';
import 'package:unwrap/features/catalog/catalog_panel.dart';
import 'package:unwrap/l10n/app_localizations.dart';

class FakeCatalogApi extends LiveCatalogApi {
  int requests = 0;
  Completer<LiveCatalogPage>? pending;

  @override
  Future<LiveCatalogPage> search({
    required String query,
    required String country,
    required String token,
    int page = 0,
  }) async {
    requests++;
    final response = pending;
    if (response != null) {
      return response.future;
    }
    return makePage('First product');
  }
}

LiveCatalogPage makePage(String title) => LiveCatalogPage([
  LiveOffer(
    id: 'one',
    title: title,
    merchant: 'Test shop',
    brand: null,
    price: null,
    priceMinor: 100,
    currency: 'CZK',
    imageUrl: '',
    productUrl: 'https://example.test/one',
    delivery: 'InStock',
  ),
], false);

void main() {
  testWidgets('background refresh keeps old cards visible until response', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => authSession.value = null);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    authSession.value = const AuthSession('token', 'Test', 'test@example.test');

    final api = FakeCatalogApi();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(body: CatalogPanel(api: api)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('First product'), findsOneWidget);
    expect(find.text('Test shop'), findsOneWidget);
    expect(find.text('In stock at seller'), findsOneWidget);
    expect(api.requests, 1);

    final pending = Completer<LiveCatalogPage>();
    api.pending = pending;
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(api.requests, 2);
    expect(find.text('First product'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);

    pending.complete(makePage('Updated product'));
    await tester.pumpAndSettle();
    expect(find.text('Updated product'), findsOneWidget);
    expect(find.text('First product'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 61));
    expect(api.requests, 2);
  });
}
