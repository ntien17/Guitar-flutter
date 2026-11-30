import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/network/api_client.dart';
import '../../core/network/learning_repository.dart';
import '../../features/auth/presentation/auth_controller.dart';
import 'page_content.dart';
import '../../app/navigation/design_frame.dart';
import '../../core/theme/design_tokens.dart';
import 'loading_view.dart';
import 'error_view.dart';

class LearningScaffold extends StatelessWidget {
  const LearningScaffold(
      {super.key,
      required this.title,
      required this.child,
      this.actions,
      this.backLocation = '/explore'});
  final String title;
  final Widget child;
  final List<Widget>? actions;
  final String backLocation;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width >= DesignLayout.wide) {
      final path = GoRouterState.of(context).uri.path;
      final section = path.startsWith('/practice') ||
              path == '/metronome' ||
              path == '/tuner'
          ? '/practice'
          : path.startsWith('/statistics')
              ? '/statistics'
              : '/explore';
      return Scaffold(
          body: SafeArea(
              child: DesignFrame(
                  section: section,
                  child: Column(children: [
                    Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 8),
                        child: Row(children: [
                          BackButton(
                              onPressed: () => context.canPop()
                                  ? context.pop()
                                  : context.go(backLocation)),
                          Expanded(
                              child: Text(title,
                                  style:
                                      Theme.of(context).textTheme.titleLarge)),
                          ...?actions
                        ])),
                    Expanded(child: child),
                  ]))));
    }
    return Scaffold(
        appBar: AppBar(
            title: Text(title),
            actions: actions,
            leading: BackButton(
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go(backLocation))),
        body: child);
  }
}

class LearningData extends ConsumerWidget {
  const LearningData({super.key, required this.path, required this.builder});
  final String path;
  final Widget Function(BuildContext, WidgetRef, String, dynamic) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider);
    if (auth.status == AuthStatus.loading) {
      return const Center(child: LoadingView());
    }
    if (!auth.signedIn || auth.userId == null) {
      return PageContent(children: [
        const SizedBox(height: 24),
        const Icon(Icons.lock_outline, size: 48),
        const SizedBox(height: 16),
        const Text('Đăng nhập để lưu hành trình học của bạn.',
            textAlign: TextAlign.center),
        const SizedBox(height: 16),
        FilledButton(
            onPressed: () => context.push('/login?next=/explore'),
            child: const Text('Đăng nhập'))
      ]);
    }
    final key = (userId: auth.userId!, path: path);
    return ref.watch(learningDataProvider(key)).when(
        loading: () => const Center(child: LoadingView()),
        error: (error, stack) => PageContent(children: [
              ErrorView(
                  message: apiErrorMessage(error),
                  onRetry: () => ref.invalidate(learningDataProvider(key)))
            ]),
        data: (data) => builder(context, ref, auth.userId!, data));
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.action, this.onTap});
  final String title;
  final String? action;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 28, bottom: 14),
      child: Row(children: [
        Expanded(
            child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
        if (action != null) TextButton(onPressed: onTap, child: Text(action!))
      ]));
}

class MetricCard extends StatelessWidget {
  const MetricCard(
      {super.key,
      required this.label,
      required this.value,
      required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 14),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            Text(label)
          ])));
}

Future<bool> runLearningAction(
    BuildContext context, Future<void> Function() action,
    {String success = 'Đã lưu.'}) async {
  try {
    await action();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(success)));
    }
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(apiErrorMessage(error))));
    }
    return false;
  }
}
