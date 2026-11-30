import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../presentation/auth_controller.dart';
import '../../../shared/widgets/app_button.dart';

enum AuthFormMode { login, register, forgot, reset }

class AuthFormScreen extends ConsumerStatefulWidget {
  const AuthFormScreen({super.key, required this.mode, this.next});
  final AuthFormMode mode;
  final String? next;
  @override
  ConsumerState<AuthFormScreen> createState() => _AuthFormScreenState();
}

class _AuthFormScreenState extends ConsumerState<AuthFormScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  String get _title => switch (widget.mode) {
        AuthFormMode.login => 'Đăng nhập',
        AuthFormMode.register => 'Đăng ký',
        AuthFormMode.forgot => 'Quên mật khẩu',
        AuthFormMode.reset => 'Đặt mật khẩu mới',
      };
  String? _emailError(String? value) => value == null ||
          value.trim().length > 254 ||
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value.trim())
      ? 'Vui lòng nhập email hợp lệ.'
      : null;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final controller = ref.read(authControllerProvider.notifier);
    final success = await switch (widget.mode) {
      AuthFormMode.login => controller.login(_email.text, _password.text),
      AuthFormMode.register => controller.register(_email.text, _password.text),
      AuthFormMode.forgot => controller.recover(_email.text),
      AuthFormMode.reset => controller.setPassword(_password.text),
    };
    if (success && mounted) {
      _password.clear();
      _confirm.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authControllerProvider);
    final disabled = state.busy ||
        state.status == AuthStatus.loading ||
        state.status == AuthStatus.unavailable;
    final reset = widget.mode == AuthFormMode.reset;
    final forgot = widget.mode == AuthFormMode.forgot;
    final register = widget.mode == AuthFormMode.register;
    String location(String path) => Uri(
            path: path,
            queryParameters:
                widget.next == null ? null : {'next': widget.next!})
        .toString();
    return Scaffold(
      appBar: AppBar(
          title: Text(_title),
          leading: BackButton(onPressed: () {
            if (reset) {
              context.go('/profile');
              return;
            }
            context.canPop() ? context.pop() : context.go('/profile');
          })),
      body: SingleChildScrollView(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
            padding: const EdgeInsets.all(24),
            child: AutofillGroup(
                child: Form(
              key: _form,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(reset ? Icons.lock_reset : Icons.music_note_rounded,
                        size: 44, color: Theme.of(context).colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(_title,
                        style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(height: 12),
                    Text(reset
                        ? 'Chọn mật khẩu mới cho tài khoản của bạn.'
                        : forgot
                            ? 'Nhập email để nhận liên kết khôi phục. Mở liên kết trên cùng trình duyệt đã gửi yêu cầu.'
                            : register
                                ? 'Tạo tài khoản để lưu hoạt động luyện tập. Có thể cần xác nhận email.'
                                : 'Tiếp tục hành trình luyện đàn của bạn.'),
                    const SizedBox(height: 24),
                    if (state.status == AuthStatus.unavailable)
                      const Text(
                          'Dịch vụ tài khoản chưa sẵn sàng. Vui lòng kiểm tra cấu hình ứng dụng.'),
                    if (state.status == AuthStatus.loading)
                      const LinearProgressIndicator(),
                    if (state.error != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(state.error!,
                              style: TextStyle(
                                  color: Theme.of(context).colorScheme.error))),
                    if (state.message != null)
                      Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(state.message!)),
                    if (!reset)
                      TextFormField(
                        key: const Key('auth-email'),
                        controller: _email,
                        enabled: !disabled,
                        decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(Icons.mail_outline)),
                        keyboardType: TextInputType.emailAddress,
                        enableIMEPersonalizedLearning: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        autofillHints: const [AutofillHints.email],
                        autocorrect: false,
                        validator: _emailError,
                        textInputAction: forgot
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onFieldSubmitted:
                            forgot ? (_) => disabled ? null : _submit() : null,
                      ),
                    if (!forgot) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                        key: const Key('auth-password'),
                        controller: _password,
                        enabled: !disabled,
                        obscureText: _obscure,
                        keyboardType: TextInputType.visiblePassword,
                        enableIMEPersonalizedLearning: false,
                        smartDashesType: SmartDashesType.disabled,
                        smartQuotesType: SmartQuotesType.disabled,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: [
                          register || reset
                              ? AutofillHints.newPassword
                              : AutofillHints.password
                        ],
                        decoration: InputDecoration(
                            labelText: reset ? 'Mật khẩu mới' : 'Mật khẩu',
                            suffixIcon: IconButton(
                                tooltip:
                                    _obscure ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                                onPressed: () =>
                                    setState(() => _obscure = !_obscure),
                                icon: Icon(_obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined))),
                        validator: (value) => value == null || value.isEmpty
                            ? 'Vui lòng nhập mật khẩu.'
                            : (register || reset) && value.length < 8
                                ? 'Mật khẩu cần ít nhất 8 ký tự.'
                                : null,
                        textInputAction: register || reset
                            ? TextInputAction.next
                            : TextInputAction.done,
                        onFieldSubmitted: register || reset
                            ? null
                            : (_) => disabled ? null : _submit(),
                      ),
                    ],
                    if (register || reset) ...[
                      const SizedBox(height: 16),
                      TextFormField(
                          key: const Key('auth-confirm'),
                          controller: _confirm,
                          enabled: !disabled,
                          obscureText: _obscure,
                          keyboardType: TextInputType.visiblePassword,
                          enableIMEPersonalizedLearning: false,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: const InputDecoration(
                              labelText: 'Nhập lại mật khẩu'),
                          validator: (value) => value != _password.text
                              ? 'Mật khẩu nhập lại chưa khớp.'
                              : null,
                          onFieldSubmitted: (_) => disabled ? null : _submit()),
                    ],
                    const SizedBox(height: 24),
                    AppButton(
                        key: const Key('auth-submit'),
                        onPressed: disabled ? null : _submit,
                        busy: state.busy,
                        label: forgot
                            ? 'Gửi liên kết khôi phục'
                            : reset
                                ? 'Cập nhật mật khẩu'
                                : _title),
                    if (!reset) ...[
                      const SizedBox(height: 12),
                      if (!register)
                        TextButton(
                            onPressed: () => context.go(location('/register')),
                            child: const Text('Tạo tài khoản')),
                      if (widget.mode != AuthFormMode.login)
                        TextButton(
                            onPressed: () => context.go(location('/login')),
                            child: const Text('Đã có tài khoản? Đăng nhập')),
                      if (!forgot)
                        TextButton(
                            onPressed: () => context.go('/forgot-password'),
                            child: const Text('Quên mật khẩu?')),
                      if (!forgot)
                        TextButton(
                            onPressed: disabled
                                ? null
                                : () {
                                    if (_emailError(_email.text) != null) {
                                      _form.currentState!.validate();
                                      return;
                                    }
                                    ref
                                        .read(authControllerProvider.notifier)
                                        .resend(_email.text);
                                  },
                            child: const Text('Gửi lại email xác nhận')),
                      TextButton(
                          onPressed: () {
                            ref
                                .read(authControllerProvider.notifier)
                                .dismissCallback();
                            context.go('/');
                          },
                          child: const Text('Tiếp tục khám phá công khai')),
                    ] else
                      TextButton(
                          onPressed: disabled
                              ? null
                              : () => ref
                                  .read(authControllerProvider.notifier)
                                  .logout(),
                          child: const Text('Hủy khôi phục và đăng xuất')),
                  ]),
            ))),
      ))),
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }
}
