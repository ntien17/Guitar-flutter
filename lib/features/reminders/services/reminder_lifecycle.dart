import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../auth/presentation/auth_controller.dart';
import 'reminder_coordinator.dart';

final reminderLifecycleProvider = Provider<void>((ref) {
  final coordinator = ref.watch(reminderCoordinatorProvider.notifier);
  ref.listen<String?>(
      authControllerProvider.select(
          (state) => state.status == AuthStatus.signedIn ? state.userId : null),
      (_, userId) {
    unawaited(coordinator.switchUser(userId).catchError((Object _) {}));
  }, fireImmediately: true);
});
