import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/providers.dart';
import '../discover/discover_screen.dart';
import '../history/history_screen.dart';
import '../profile/profile_screen.dart';
import '../rides/my_rides_screen.dart';

/// Tabs live on the root navigator (not a shell navigator) so ride-card Hero
/// transitions can fly into the full-screen ride details. The tab bar is the
/// translucent, blurred iOS tab bar; switching tabs cross-fades.
class HomeShell extends ConsumerWidget {
  const HomeShell({super.key});

  static const _tabs = [DiscoverScreen(), MyRidesScreen(), HistoryScreen(), ProfileScreen()];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(homeTabProvider);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Scaffold(
      extendBody: true,
      body: Stack(
        children: [
          for (var i = 0; i < _tabs.length; i++)
            IgnorePointer(
              ignoring: i != tab,
              child: AnimatedOpacity(
                opacity: i == tab ? 1 : 0,
                duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                child: AnimatedScale(
                  scale: i == tab || reduce ? 1 : .975,
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  child: TickerMode(
                    enabled: i == tab,
                    // Hidden tabs must not take part in Hero flights (the same
                    // ride card can exist on two tabs).
                    child: HeroMode(
                      enabled: i == tab,
                      child: ExcludeSemantics(excluding: i != tab, child: _tabs[i]),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: CupertinoTabBar(
        currentIndex: tab,
        activeColor: context.tint,
        inactiveColor: AppColors.gray,
        backgroundColor: (context.isDark ? const Color(0xFF161616) : const Color(0xFFF9F9F9))
            .withValues(alpha: 0.88),
        border: Border(top: BorderSide(color: context.separator, width: 0.5)),
        height: 54,
        onTap: (i) {
          HapticFeedback.selectionClick();
          ref.read(homeTabProvider.notifier).select(i);
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.map),
            activeIcon: Icon(CupertinoIcons.map_fill),
            label: 'Discover',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.car_detailed),
            activeIcon: Icon(CupertinoIcons.car_fill),
            label: 'My Rides',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.clock),
            activeIcon: Icon(CupertinoIcons.clock_fill),
            label: 'History',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.person_crop_circle),
            activeIcon: Icon(CupertinoIcons.person_crop_circle_fill),
            label: 'Profile',
          ),
        ],
      ),
    );
  }
}
