import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../presentation/auth_controller.dart';

class AuthCallbackScreen extends ConsumerWidget {
  const AuthCallbackScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(authControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Xác nhận liên kết')),
      body: SingleChildScrollView(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            if (state.status == AuthStatus.loading) ...[
              const CircularProgressIndicator(),
              const SizedBox(height: 20),
              const Text('Đang xác nhận liên kết…'),
            ] else ...[
              const Icon(Icons.link_off, size: 48),
              const SizedBox(height: 20),
              Text(state.error ??
                  'Không tìm thấy liên kết xác thực hợp lệ hoặc dịch vụ chưa được cấu hình.'),
              const SizedBox(height: 20),
              FilledButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Đến đăng nhập')),
              TextButton(
                  onPressed: () => context.go('/forgot-password'),
                  child: const Text('Yêu cầu khôi phục mới')),
              TextButton(
                  onPressed: () {
                    ref.read(authControllerProvider.notifier).dismissCallback();
                    context.go('/');
                  },
                  child: const Text('Về trang chủ')),
            ],
          ]),
        ),
      ))),
    );
  }
}
