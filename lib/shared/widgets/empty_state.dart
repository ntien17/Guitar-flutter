import 'package:flutter/material.dart';
import '../../core/theme/design_tokens.dart';

class EmptyState extends StatelessWidget {
  const EmptyState(
      {super.key,
      required this.title,
      this.message,
      this.icon = Icons.music_note_outlined,
      this.action});
  final String title;
  final String? message;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(DesignSpace.xl),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon,
            size: DesignLayout.touchTarget,
            color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: DesignSpace.lg),
        Text(title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium),
        if (message != null) ...[
          const SizedBox(height: DesignSpace.sm),
          Text(message!, textAlign: TextAlign.center)
        ],
        if (action != null) ...[
          const SizedBox(height: DesignSpace.lg),
          action!
        ],
      ]));
}
