import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/wishes/reservation_controls.dart';
import 'package:unwrap/l10n/app_localizations.dart';

void main() {
  Future<void> renderControls(
    WidgetTester tester, {
    required String state,
    required bool isMine,
    required ValueChanged<ReservationAction> onAction,
    bool busy = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ReservationControls(
            reservation: {'state': state, 'is_mine': isMine},
            busy: busy,
            onAction: onAction,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Available gift can be reserved', (tester) async {
    ReservationAction? action;
    await renderControls(
      tester,
      state: 'available',
      isMine: false,
      onAction: (value) => action = value,
    );
    await tester.tap(find.byType(FilledButton));

    expect(action, ReservationAction.reserve);
  });

  testWidgets('Another buyer cannot modify a reservation', (tester) async {
    await renderControls(
      tester,
      state: 'reserved',
      isMine: false,
      onAction: (_) => fail('Unexpected action'),
    );

    expect(find.text('Someone has already reserved this gift'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('Buyer can mark the gift purchased', (tester) async {
    ReservationAction? action;
    await renderControls(
      tester,
      state: 'reserved',
      isMine: true,
      onAction: (value) => action = value,
    );
    await tester.tap(find.byType(FilledButton));

    expect(action, ReservationAction.purchase);
  });

  testWidgets('Purchased gift must be unmarked before cancellation', (
    tester,
  ) async {
    ReservationAction? action;
    await renderControls(
      tester,
      state: 'purchased',
      isMine: true,
      onAction: (value) => action = value,
    );

    expect(find.byType(TextButton), findsNothing);
    await tester.tap(find.byType(OutlinedButton));
    expect(action, ReservationAction.undoPurchase);
  });
}
