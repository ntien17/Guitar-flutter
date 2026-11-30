import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guitar_learning/app.dart';
import 'package:guitar_learning/core/services/supabase_bootstrap.dart';

void main() {
  for (final status in [
    SupabaseStartupStatus.missingConfiguration,
    SupabaseStartupStatus.invalidConfiguration,
    SupabaseStartupStatus.initializationFailed,
  ]) {
    testWidgets('$status is visible and public tabs still work',
        (tester) async {
      final message = 'Trạng thái kiểm thử: ${status.name}';
      await tester.pumpWidget(ProviderScope(overrides: [
        supabaseStartupProvider.overrideWithValue(
            SupabaseStartupResult.unavailable(status, message)),
      ], child: const GuitarLearningApp()));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      for (final tab in ['Khám phá', 'Cá nhân', 'Trang chủ', 'Yêu thích']) {
        await tester.tap(find.descendant(
            of: find.byType(NavigationBar), matching: find.text(tab)));
        await tester.pumpAndSettle();
        if (tab == 'Yêu thích') {
          expect(find.byType(NavigationBar), findsNothing);
          expect(find.byKey(const Key('auth-submit')), findsOneWidget);
        }
        expect(find.text(message), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
