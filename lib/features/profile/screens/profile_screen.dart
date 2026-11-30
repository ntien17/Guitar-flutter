import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../../core/network/api_client.dart';
import '../services/profile_service.dart';
import '../../../core/theme/design_tokens.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    return PageContent(children: [
      Text('Cá nhân', style: Theme.of(context).textTheme.headlineLarge),
      const SizedBox(height: DesignSpace.xl),
      Card(
          child: Padding(
              padding: const EdgeInsets.all(DesignSpace.xl),
              child: Column(children: [
                if (!auth.signedIn)
                  const CircleAvatar(
                      radius: 36, child: Icon(Icons.person_outline, size: 36)),
                const SizedBox(height: DesignSpace.lg),
                Text(
                    auth.signedIn
                        ? (auth.email ?? 'Tài khoản của bạn')
                        : 'Góc nhạc của bạn',
                    style: Theme.of(context).textTheme.titleLarge,
                    textAlign: TextAlign.center),
                const SizedBox(height: DesignSpace.md),
                if (auth.status == AuthStatus.loading)
                  const CircularProgressIndicator()
                else if (!auth.signedIn) ...[
                  const Text('Đăng nhập để truy cập nội dung cá nhân.',
                      textAlign: TextAlign.center),
                  const SizedBox(height: DesignSpace.lg),
                  FilledButton(
                      onPressed: () => context.push('/login?next=/profile'),
                      child: const Text('Đăng nhập')),
                  TextButton(
                      onPressed: () => context.push('/register'),
                      child: const Text('Tạo tài khoản')),
                ] else ...[
                  _ProfileDetails(userId: auth.userId!),
                  const SizedBox(height: DesignSpace.lg),
                  OutlinedButton(
                      onPressed: auth.busy
                          ? null
                          : () async {
                              final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                          title: const Text(
                                              'Đăng xuất tài khoản?'),
                                          content: const Text(
                                              'Dữ liệu chờ đồng bộ vẫn được giữ riêng cho tài khoản này trên thiết bị.'),
                                          actions: [
                                            TextButton(
                                                onPressed: () => Navigator.pop(
                                                    context, false),
                                                child: const Text('Ở lại')),
                                            FilledButton(
                                                onPressed: () => Navigator.pop(
                                                    context, true),
                                                child: const Text(
                                                    'Xác nhận đăng xuất')),
                                          ]));
                              if (confirmed == true &&
                                  context.mounted &&
                                  ref.read(authControllerProvider).userId ==
                                      auth.userId) {
                                await ref
                                    .read(authControllerProvider.notifier)
                                    .logout();
                              }
                            },
                      child: const Text('Đăng xuất')),
                ],
                if (auth.error != null)
                  Text(auth.error!,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (auth.message != null) Text(auth.message!),
                if (auth.profileProblem) ...[
                  const SizedBox(height: DesignSpace.lg),
                  const Text(
                      'Đã đăng nhập nhưng chưa thể chuẩn bị hồ sơ. Hãy kiểm tra kết nối API và quyền truy cập.',
                      textAlign: TextAlign.center),
                  TextButton(
                      onPressed: auth.busy
                          ? null
                          : () => ref
                              .read(authControllerProvider.notifier)
                              .ensureProfile(),
                      child: const Text('Thử lại hồ sơ')),
                ],
              ]))),
      const SizedBox(height: DesignSpace.xl),
      Card(
          child: Column(children: [
        ListTile(
            leading: const Icon(Icons.bar_chart_rounded),
            title: const Text('Thống kê luyện tập'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/statistics')),
        ListTile(
            leading: const Icon(Icons.notifications_none_rounded),
            title: const Text('Nhắc nhở luyện tập'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/reminders')),
      ])),
    ]);
  }
}

class _ProfileDetails extends ConsumerWidget {
  const _ProfileDetails({required this.userId});
  final String userId;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(ownProfileProvider(userId)).when(
            loading: () => const CircularProgressIndicator(),
            error: (error, _) => Column(children: [
              Text(apiErrorMessage(error)),
              TextButton(
                  onPressed: () => ref.invalidate(ownProfileProvider(userId)),
                  child: const Text('Tải lại hồ sơ'))
            ]),
            data: (profile) => Column(children: [
              if (profile == null) ...[
                const Text('Chưa có hồ sơ.'),
                TextButton(
                    onPressed: () => ref
                        .read(authControllerProvider.notifier)
                        .ensureProfile(),
                    child: const Text('Chuẩn bị hồ sơ')),
              ] else ...[
                if (profile.avatarUrl == null)
                  CircleAvatar(
                      radius: DesignSpace.xxl,
                      child: Text(
                          profile.fullName.trim().isEmpty
                              ? '?'
                              : profile.fullName
                                  .trim()
                                  .characters
                                  .first
                                  .toUpperCase(),
                          style: Theme.of(context).textTheme.headlineSmall)),
                const SizedBox(height: DesignSpace.lg),
                Text(profile.fullName,
                    key: const Key('profile-name'),
                    style: Theme.of(context).textTheme.titleLarge),
                if (profile.avatarUrl != null)
                  Padding(
                      padding: const EdgeInsets.all(DesignSpace.sm),
                      child: ClipOval(
                          child: Image.network(profile.avatarUrl!,
                              width: 72,
                              height: 72,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stack) =>
                                  const Icon(Icons.person_outline, size: 48)))),
                Text('Trình độ: ${switch (profile.level) {
                  'basic' => 'Cơ bản',
                  'intermediate' => 'Trung cấp',
                  'advanced' => 'Nâng cao',
                  _ => profile.level ?? 'Chưa có'
                }}'),
                if (profile.createdAt != null)
                  Text(
                      'Tham gia từ ${profile.createdAt!.day}/${profile.createdAt!.month}/${profile.createdAt!.year}'),
                TextButton(
                    onPressed: () => context.push('/profile/edit'),
                    child: const Text('Chỉnh sửa hồ sơ')),
                TextButton(
                    onPressed: () => ref.invalidate(ownProfileProvider(userId)),
                    child: const Text('Tải lại hồ sơ')),
              ],
            ]),
          );
}
