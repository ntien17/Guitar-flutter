import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/theme/design_tokens.dart';

class CourseBanner extends StatelessWidget {
  const CourseBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DesignRadius.card),
        gradient: const LinearGradient(
            colors: [DesignColors.primary, DesignColors.darkBg],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesignSpace.xl),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.music_note_rounded,
              size: 40, color: AppColors.cardBg),
          const SizedBox(height: 20),
          const Text('MỖI NGÀY MỘT CHÚT TIẾN BỘ',
              style: TextStyle(
                  color: AppColors.primaryLight,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2)),
          const SizedBox(height: 8),
          Text('Chạm dây đàn.\nChạm cảm hứng.',
              style: Theme.of(context)
                  .textTheme
                  .headlineLarge
                  ?.copyWith(color: AppColors.cardBg)),
          const SizedBox(height: 12),
          const Text(
              'Từ hợp âm đầu tiên đến những giai điệu của riêng bạn.\nHọc từng bước, luyện từng ngày.',
              style: TextStyle(color: AppColors.primaryLight, height: 1.6)),
          const SizedBox(height: 20),
          FilledButton.tonalIcon(
            onPressed: () => context.push('/lessons'),
            icon: const Icon(Icons.arrow_forward_rounded),
            label: const Text('Xem lộ trình học'),
          ),
        ]),
      ),
    );
  }
}
