import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/widgets/page_content.dart';
import '../../auth/presentation/auth_controller.dart';
import '../models/reminder_config_model.dart';
import '../services/reminder_coordinator.dart';
import '../services/reminder_service.dart';

class ReminderSettingsScreen extends ConsumerWidget {
  const ReminderSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(authControllerProvider).userId;
    return Scaffold(
        appBar: AppBar(
            title: const Text('Nhắc nhở luyện tập'),
            leading: BackButton(
                onPressed: () =>
                    context.canPop() ? context.pop() : context.go('/profile'))),
        body: id == null
            ? const Center(child: Text('Vui lòng đăng nhập.'))
            : ref.watch(ownReminderProvider(id)).when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => PageContent(children: [
                      Text(apiErrorMessage(error)),
                      TextButton(
                          onPressed: () =>
                              ref.invalidate(ownReminderProvider(id)),
                          child: const Text('Thử lại'))
                    ]),
                data: (config) =>
                    _ReminderForm(key: ValueKey(id), config: config)));
  }
}

class _ReminderForm extends ConsumerStatefulWidget {
  const _ReminderForm({super.key, required this.config});
  final ReminderConfigModel config;
  @override
  ConsumerState<_ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends ConsumerState<_ReminderForm> {
  final _form = GlobalKey<FormState>();
  late bool _enabled = widget.config.isEnabled;
  late final _time = TextEditingController(text: widget.config.time);
  late final Set<int> _days = widget.config.days.toSet();
  bool _busy = false;
  String? _feedback;
  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final id = widget.config.userId;
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final saved = await ref.read(reminderServiceProvider).save(
          userId: id,
          enabled: _enabled,
          time: _time.text.trim(),
          days: _days.toList()..sort());
      if (!mounted || ref.read(authControllerProvider).userId != id) return;
      var feedback = 'Đã lưu nhắc nhở.';
      try {
        await ref.read(reminderCoordinatorProvider).syncSaved(id, saved);
      } catch (_) {
        feedback = 'Đã lưu trên máy chủ; hãy thử đồng bộ lại thông báo.';
      }
      if (!mounted || ref.read(authControllerProvider).userId != id) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(feedback)));
      ref.invalidate(ownReminderProvider(id));
    } catch (error) {
      if (mounted) setState(() => _feedback = apiErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final coordinator = ref.watch(reminderCoordinatorProvider);
    return Form(
        key: _form,
        child: PageContent(children: [
          const Text(
              'Giờ nhắc theo múi giờ Việt Nam (UTC+7). Android có thể nhắc trễ khi máy tiết kiệm pin.'),
          if (!widget.config.persisted)
            const Text(
                'Chưa có cài đặt đã lưu. Mặc định 20:00, thứ Hai đến thứ Sáu; bấm Lưu để tạo.'),
          if (!coordinator.scheduler.isSupported)
            const Text(
                'Thiết bị này chỉ lưu cài đặt; thông báo cục bộ hỗ trợ Android/iOS.'),
          SwitchListTile(
              title: const Text('Bật nhắc luyện tập'),
              value: _enabled,
              onChanged:
                  _busy ? null : (value) => setState(() => _enabled = value)),
          TextFormField(
              key: const Key('reminder-time'),
              controller: _time,
              enabled: !_busy,
              decoration: const InputDecoration(labelText: 'Giờ nhắc (HH:mm)'),
              validator: (value) => RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')
                      .hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Giờ hợp lệ từ 00:00 đến 23:59.'),
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            for (var day = 1; day <= 7; day++)
              FilterChip(
                  label: Text(day == 7 ? 'CN' : 'T${day + 1}'),
                  selected: _days.contains(day),
                  onSelected: _busy
                      ? null
                      : (selected) => setState(() {
                            selected ? _days.add(day) : _days.remove(day);
                          }))
          ]),
          const Text('Không chọn ngày: không có lịch thông báo trên thiết bị.'),
          const SizedBox(height: 16),
          if (_feedback != null)
            Text(_feedback!, key: const Key('reminder-feedback')),
          if (coordinator.problem != null) Text(coordinator.problem!),
          FilledButton(
              key: const Key('reminder-save'),
              onPressed: _busy ? null : _save,
              child: Text(_busy ? 'Đang lưu…' : 'Lưu nhắc nhở')),
          TextButton(
              onPressed: _busy
                  ? null
                  : () =>
                      ref.invalidate(ownReminderProvider(widget.config.userId)),
              child: const Text('Tải lại cài đặt')),
          if (coordinator.scheduler.isSupported)
            TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        try {
                          await coordinator.switchUser(widget.config.userId,
                              force: true);
                        } catch (_) {/* Reported by coordinator. */}
                      },
                child: const Text('Đồng bộ lại thông báo')),
        ]));
  }
}
