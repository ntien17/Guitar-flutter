import 'package:flutter/material.dart';
import 'empty_state.dart';

class ErrorView extends StatelessWidget {
  const ErrorView(
      {super.key,
      required this.message,
      required this.onRetry,
      this.retryLabel = 'Thử lại'});
  final String message, retryLabel;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
      liveRegion: true,
      child: EmptyState(
          title: 'Chưa tải được dữ liệu',
          message: message,
          icon: Icons.wifi_off_rounded,
          action: TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: Text(retryLabel))));
}
