import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/features/auth/auth_session.dart';
import 'package:unwrap/features/family/family_member.dart';
import 'package:unwrap/features/home/family_preview.dart';
import 'package:unwrap/l10n/app_localizations.dart';

void main() {
  testWidgets('homepage shows four other members until expanded', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const account = AuthSession('token', 'Me', 'me@example.test', userId: 'me');
    final family = FamilyGroup(
      id: 'family',
      name: 'Family',
      members: [
        const FamilyMember(id: 'me', name: 'Me'),
        for (var index = 1; index <= 6; index++)
          FamilyMember(id: '$index', name: 'Member $index'),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListView(
            children: [
              FamilyPreview(
                account: account,
                families: [family],
                onManage: () {},
                onMemberClosed: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Me'), findsNothing);
    expect(find.text('Member 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Member 5'), findsNothing);

    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(find.text('Member 6'), findsOneWidget);

    await tester.ensureVisible(find.text('Show less'));
    await tester.tap(find.text('Show less'));
    await tester.pumpAndSettle();
    expect(find.text('Member 5'), findsNothing);
  });
}
