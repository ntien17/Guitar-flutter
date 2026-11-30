import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'shared/widgets/backend_status_banner.dart';
import 'features/reminders/services/reminder_lifecycle.dart';
import 'features/progress/services/progress_service.dart';

class GuitarLearningApp extends ConsumerWidget {
  const GuitarLearningApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(reminderLifecycleProvider);
    ref.watch(progressLifecycleProvider);
    return MaterialApp.router(
      title: 'Guitar Learning',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routerConfig: ref.watch(appRouterProvider),
      builder: (context, child) => Column(children: [
        const BackendStatusBanner(),
        Expanded(child: child ?? const SizedBox.shrink()),
      ]),
    );
  }
}
