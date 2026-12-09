import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../screens/home_page.dart';
import '../screens/about_page.dart';
import '../screens/redeem_page.dart';
import '../screens/market_page.dart';
import '../screens/profile_page.dart';
import '../theme.dart';
import '../widgets/christmas.dart';

class MainNavigation extends StatefulWidget {
  final String memberCode;

  const MainNavigation({
    super.key,
    required this.memberCode,
  });

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}

class _MainNavigationState extends State<MainNavigation> {
  int _currentIndex = 0;

  // Tabs are built the first time they are opened and then kept alive,
  // so switching tabs does not reload data or reset scroll position.
  final Set<int> _visited = {0};

  static const _items = [
    _NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
    _NavItem(Icons.info_outline, Icons.info_rounded, 'About'),
    _NavItem(Icons.card_giftcard_outlined, Icons.card_giftcard_rounded, 'Redeem'),
    _NavItem(Icons.storefront_outlined, Icons.storefront_rounded, 'Market'),
    _NavItem(Icons.person_outline, Icons.person_rounded, 'Profile'),
  ];

  Widget _buildPage(int index) {
    switch (index) {
      case 0:
        return const HomePage();
      case 1:
        return const AboutPage();
      case 2:
        return RedeemPage(memberCode: widget.memberCode);
      case 3:
        return const MarketPage();
      default:
        return const ProfilePage();
    }
  }

  void _onTap(int index) {
    if (index == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() {
      _currentIndex = index;
      _visited.add(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(
            index: _currentIndex,
            children: List.generate(
              _items.length,
              (i) => _visited.contains(i) ? _buildPage(i) : const SizedBox.shrink(),
            ),
          ),
          // Christmas season: light snow over every tab (never blocks taps)
          if (christmasOn()) const Positioned.fill(child: SnowOverlay()),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.navBar,
          border: Border(top: BorderSide(color: AppColors.outline, width: 0.5)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: List.generate(_items.length, (i) {
                final item = _items[i];
                final selected = i == _currentIndex;
                return Expanded(
                  child: InkResponse(
                    onTap: () => _onTap(i),
                    radius: 36,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          decoration: BoxDecoration(
                            color: selected ? AppColors.amber.withValues(alpha: 0.18) : Colors.transparent,
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                          ),
                          child: Icon(
                            selected ? item.activeIcon : item.icon,
                            color: selected ? AppColors.amber : AppColors.textMuted,
                            size: 24,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.label,
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                            color: selected ? AppColors.amber : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
