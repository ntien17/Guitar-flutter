import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:app_links/app_links.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/services/supabase_bootstrap.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/auth/domain/auth_links.dart';
import 'features/auth/data/auth_browser.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Uri? initialUri;
  if (kIsWeb) {
    initialUri = Uri.base;
  } else {
    try {
      initialUri = await AppLinks().getInitialLink();
    } catch (_) {/* No link. */}
  }
  if (initialUri != null && AuthCallbackData.parse(initialUri) != null) {
    clearAuthBrowserUrl();
  }
  final startup = await const SupabaseBootstrap().initialize(
    SupabaseConfig.fromEnvironment(),
  );
  runApp(ProviderScope(
    overrides: [
      supabaseStartupProvider.overrideWithValue(startup),
      authEntryProvider.overrideWithValue(initialUri)
    ],
    child: const GuitarLearningApp(),
  ));
}
