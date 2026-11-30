import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/supabase_bootstrap.dart';

class BackendStatusBanner extends ConsumerWidget {
  const BackendStatusBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startup = ref.watch(supabaseStartupProvider);
    final scheme = Theme.of(context).colorScheme;
    final initialized = startup.status == SupabaseStartupStatus.initialized;
    return Material(
      color: initialized ? scheme.primaryContainer : scheme.secondaryContainer,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Row(children: [
                Icon(initialized
                    ? Icons.cloud_done_outlined
                    : Icons.info_outline),
                const SizedBox(width: 12),
                Expanded(
                    child: Text(startup.message,
                        style: Theme.of(context).textTheme.bodySmall)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
