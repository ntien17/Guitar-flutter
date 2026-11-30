import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../models/user_profile_model.dart';
import '../services/profile_service.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../core/theme/design_tokens.dart';

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(authControllerProvider).userId;
    return Scaffold(
        appBar: AppBar(
            title: const Text('Chỉnh sửa hồ sơ'),
            leading: BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/profile'))),
        body: userId == null
            ? const Center(child: Text('Vui lòng đăng nhập.'))
            : ref.watch(ownProfileProvider(userId)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => PageContent(children: [
                      Text(apiErrorMessage(error)),
                      TextButton(
                          onPressed: () =>
                              ref.invalidate(ownProfileProvider(userId)),
                          child: const Text('Thử lại'))
                    ]),
                data: (profile) => profile == null
                    ? const Center(
                        child: Text('Hãy chuẩn bị hồ sơ trong trang Cá nhân.'))
                    : _EditForm(key: ValueKey(userId), profile: profile)));
  }
}

class _EditForm extends ConsumerStatefulWidget {
  const _EditForm({super.key, required this.profile});
  final UserProfileModel profile;
  @override
  ConsumerState<_EditForm> createState() => _EditFormState();
}

class _EditFormState extends ConsumerState<_EditForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _avatar =
      TextEditingController(text: widget.profile.avatarUrl ?? '');
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _name.dispose();
    _avatar.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final id = widget.profile.id;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(profileServiceProvider).update(
          userId: id,
          fullName: _name.text,
          avatarUrl: _avatar.text.trim().isEmpty ? null : _avatar.text.trim());
      if (!mounted || ref.read(authControllerProvider).userId != id) return;
      ref.invalidate(ownProfileProvider(id));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã lưu hồ sơ.')));
      context.canPop() ? context.pop() : context.go('/profile');
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
      key: _form,
      child: PageContent(children: [
        Text('Hồ sơ của bạn', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: DesignSpace.sm),
        const Text(
            'Chỉnh sửa tên và ảnh đại diện. Email và trình độ do hệ thống quản lý.'),
        const SizedBox(height: DesignSpace.xl),
        TextFormField(
            key: const Key('profile-full-name'),
            controller: _name,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Tên hiển thị'),
            maxLength: 100,
            validator: (value) => value == null || value.trim().isEmpty
                ? 'Vui lòng nhập tên.'
                : null),
        const SizedBox(height: DesignSpace.lg),
        TextFormField(
            key: const Key('profile-avatar-url'),
            controller: _avatar,
            enabled: !_busy,
            decoration: const InputDecoration(
                labelText: 'URL ảnh đại diện HTTPS (tùy chọn)'),
            maxLength: 2048,
            validator: (value) {
              if (value == null || value.trim().isEmpty) return null;
              final uri = Uri.tryParse(value.trim());
              return uri == null ||
                      uri.scheme != 'https' ||
                      uri.host.isEmpty ||
                      uri.userInfo.isNotEmpty
                  ? 'Hãy nhập URL HTTPS hợp lệ.'
                  : null;
            }),
        const SizedBox(height: DesignSpace.lg),
        if (_error != null)
          Text(_error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error)),
        AppButton(
            key: const Key('profile-save'),
            onPressed: _busy ? null : _save,
            busy: _busy,
            label: _busy ? 'Đang lưu…' : 'Lưu hồ sơ'),
      ]));
}
