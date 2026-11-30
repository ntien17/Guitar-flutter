import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'design_frame.dart';
import '../../core/theme/design_tokens.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey _shellContentKey = GlobalKey(debugLabel: 'app-shell-content');

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    const destinations = [
      NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Trang chủ'),
      NavigationDestination(
          icon: Icon(Icons.explore_outlined),
          selectedIcon: Icon(Icons.explore),
          label: 'Khám phá'),
      NavigationDestination(
          icon: Icon(Icons.favorite_border),
          selectedIcon: Icon(Icons.favorite),
          label: 'Yêu thích'),
      NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Cá nhân'),
    ];
    final wide = MediaQuery.sizeOf(context).width >= DesignLayout.wide;
    final shellChild = KeyedSubtree(
      key: _shellContentKey,
      child: navigationShell,
    );
    return PopScope(
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        body: SafeArea(
            child: wide
                ? DesignFrame(
                    section: [
                      '/',
                      '/explore',
                      '/favorites',
                      '/profile'
                    ][navigationShell.currentIndex],
                    child: shellChild)
                : shellChild),
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: navigationShell.currentIndex,
                onDestinationSelected: (index) => navigationShell.goBranch(
                    index,
                    initialLocation: index == navigationShell.currentIndex),
                destinations: destinations,
              ),
      ),
    );
  }
}
