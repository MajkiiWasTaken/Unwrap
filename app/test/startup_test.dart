import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:unwrap/core/settings/api_config.dart';
import 'package:unwrap/features/auth/auth_session.dart'
    show sessionRestoreFailed;
import 'package:unwrap/features/startup/startup_gate.dart';
import 'package:unwrap/features/startup/animation_preview.dart';
import 'package:unwrap/features/startup/unwrap_animation.dart';
import 'package:unwrap/l10n/app_localizations.dart';

void main() {
  test('release origin requires HTTPS and an explicit domain', () {
    expect(validReleaseOrigin('https://api.example.com'), isTrue);
    for (final invalid in [
      'http://api.example.com',
      'https://127.0.0.1',
      'https://localhost',
      'https://api.example.com/',
      'https://user@api.example.com',
      'https://api.example.com:8443',
      'https://api.example.com/api',
    ]) {
      expect(validReleaseOrigin(invalid), isFalse, reason: invalid);
    }
  });

  testWidgets('gift animation paints each stage on a narrow phone', (
    tester,
  ) async {
    for (var frame = 0; frame <= 50; frame++) {
      final progress = frame / 50;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 240,
                child: UnwrapAnimation(
                  progress: AlwaysStoppedAnimation<double>(progress),
                ),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull, reason: 'progress $progress');
    }
  });

  testWidgets('animation appears before the session is restored', (
    tester,
  ) async {
    sessionRestoreFailed.value = false;
    final restore = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StartupGate(
          restore: () => restore.future,
          child: const Scaffold(body: Text('Ready')),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(UnwrapAnimation), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1250));
    expect(find.text('Ready'), findsNothing);
    restore.complete();
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('fast restoration still allows the full logo animation', (
    tester,
  ) async {
    sessionRestoreFailed.value = false;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: child!,
        ),
        home: StartupGate(
          restore: () async {},
          child: const Scaffold(body: Text('Ready')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3550));
    expect(find.byType(UnwrapAnimation), findsOneWidget);
    expect(find.text('Ready'), findsNothing);
    final animation = tester
        .widget<UnwrapAnimation>(find.byType(UnwrapAnimation))
        .progress;
    expect(animation.value, greaterThan(0.86));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
    expect(find.byType(UnwrapAnimation), findsNothing);
  });

  testWidgets('disabled startup animation still waits for the account', (
    tester,
  ) async {
    sessionRestoreFailed.value = false;
    final restore = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StartupGate(
          playAnimation: false,
          restore: () => restore.future,
          child: const Scaffold(body: Text('Ready')),
        ),
      ),
    );
    await tester.pump();
    expect(
      tester
          .widget<UnwrapAnimation>(find.byType(UnwrapAnimation))
          .progress
          .value,
      1.0,
    );
    expect(find.text('Ready'), findsNothing);
    restore.complete();
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('preview can replay without restarting the application', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: false),
          child: child!,
        ),
        home: const Scaffold(body: AnimationPreview()),
      ),
    );
    await tester.pumpAndSettle();
    final animation = tester
        .widget<UnwrapAnimation>(find.byType(UnwrapAnimation))
        .progress;
    expect(animation.value, 1.0);
    await tester.tap(find.text('Replay'));
    await tester.pump();
    expect(animation.value, lessThan(0.1));
    await tester.pumpAndSettle();
    expect(animation.value, 1.0);
  });

  testWidgets('failed session restoration offers retry and offline mode', (
    tester,
  ) async {
    sessionRestoreFailed.value = false;
    var fail = true;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StartupGate(
          restore: () async {
            sessionRestoreFailed.value = fail;
          },
          child: const Scaffold(body: Text('Ready')),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1250));
    await tester.pumpAndSettle();
    expect(find.text('Continue without signing in'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
  });
}
