import 'package:flutter/material.dart';
import '../../core/theme/design_tokens.dart';

/// Keeps the label stable during submission and prevents repeated taps.
class AppButton extends StatelessWidget {
  const AppButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  @override
  Widget build(BuildContext context) => FilledButton(
        onPressed: busy ? null : onPressed,
        child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DesignSpace.sm,
            children: [
              if (busy)
                SizedBox(
                    width: DesignType.label,
                    height: DesignType.label,
                    child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Theme.of(context).colorScheme.primary)),
              Text(label, textAlign: TextAlign.center),
            ]),
      );
}
