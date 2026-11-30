import 'package:flutter/material.dart';
import '../../core/theme/design_tokens.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Đang tải…'});
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.all(DesignSpace.xl),
      child: Semantics(
          liveRegion: true,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: DesignSpace.lg),
            Text(label)
          ])));
}
