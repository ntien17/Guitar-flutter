import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/design_tokens.dart';

/// Desktop adaptation of the shared application shell.
/// All entries navigate to implemented application screens.
class DesignFrame extends StatelessWidget {
  const DesignFrame(
      {super.key, required this.child, this.section = '/explore'});
  final Widget child;
  final String section;
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
            height: 66,
            padding: const EdgeInsets.symmetric(horizontal: DesignSpace.xl),
            decoration: const BoxDecoration(
                color: DesignColors.cardBg,
                border: Border(bottom: BorderSide(color: DesignColors.border))),
            child: Row(children: [
              const Text('🎸', style: TextStyle(fontSize: DesignType.heading)),
              const SizedBox(width: 12),
              const Text('Guitar Learning',
                  style: TextStyle(
                      fontSize: DesignType.title, fontWeight: FontWeight.w700)),
              const Spacer(),
              TextButton.icon(
                  onPressed: () => context.go('/profile'),
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Cá nhân'))
            ])),
        Expanded(
            child:
                Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
              key: const Key('desktop-sidebar'),
              width: 256,
              padding: const EdgeInsets.all(DesignSpace.lg),
              decoration: const BoxDecoration(
                  color: DesignColors.lightBg,
                  border:
                      Border(right: BorderSide(color: DesignColors.border))),
              child: Material(
                  color: Colors.transparent,
                  child: SingleChildScrollView(
                      child: Column(children: [
                    for (final item in [
                      ('/', 'Trang chủ', '🏠'),
                      ('/explore', 'Lý thuyết', '📖'),
                      ('/practice', 'Luyện tập', '🎵'),
                      ('/statistics', 'Tiến độ', '📊'),
                      ('/favorites', 'Yêu thích', '♡'),
                      ('/profile', 'Cá nhân', '👤')
                    ])
                      Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                              dense: true,
                              minTileHeight: DesignLayout.touchTarget,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(
                                      DesignRadius.control)),
                              selected: section == item.$1,
                              selectedTileColor: DesignColors.primary,
                              selectedColor: DesignColors.cardBg,
                              leading: Text(item.$3,
                                  style: const TextStyle(
                                      fontSize: DesignType.title)),
                              title: Text(item.$2),
                              onTap: () => context.go(item.$1))),
                  ])))),
          Expanded(child: child),
        ])),
      ]);
}
