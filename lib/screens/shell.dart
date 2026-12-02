import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models.dart';
import 'ai_check.dart';
import 'home.dart';
import 'orders.dart';
import 'products.dart';
import 'profile.dart';
import 'quote.dart';
import 'vendor.dart';

class _Dest {
  const _Dest(this.icon, this.selectedIcon, this.en, this.bm, this.page);

  final IconData icon;
  final IconData selectedIcon;
  final String en;
  final String bm;
  final Widget page;
}

/// One shell per role: bottom navigation bar in portrait, navigation rail
/// when the screen is wide (landscape phone or tablet).
class RoleShell extends StatefulWidget {
  const RoleShell({super.key, required this.role});

  final Role role;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  // Built once so each tab keeps its scroll position and state.
  late final List<_Dest> _dests = switch (widget.role) {
    Role.customer => [
      _Dest(
        Icons.home_outlined,
        Icons.home,
        'Home',
        'Utama',
        CustomerHomeScreen(onStartOrder: () => _go(1), onSeeOrders: () => _go(2)),
      ),
      const _Dest(Icons.storefront_outlined, Icons.storefront, 'Shop', 'Kedai', QuoteScreen()),
      const _Dest(Icons.receipt_long_outlined, Icons.receipt_long, 'Orders', 'Pesanan', OrdersScreen()),
      const _Dest(Icons.person_outline, Icons.person, 'Profile', 'Profil', ProfileScreen()),
    ],
    Role.owner => [
      _Dest(
        Icons.today_outlined,
        Icons.today,
        'Today',
        'Hari ini',
        OwnerTodayScreen(onSeeOrders: () => _go(1), onSeeProducts: () => _go(3)),
      ),
      const _Dest(Icons.receipt_long_outlined, Icons.receipt_long, 'Orders', 'Pesanan', OrdersScreen(ownerMode: true)),
      const _Dest(Icons.auto_awesome_outlined, Icons.auto_awesome, 'Check', 'Semak', AiCheckScreen()),
      const _Dest(Icons.inventory_2_outlined, Icons.inventory_2, 'Products', 'Produk', ProductsScreen()),
      const _Dest(Icons.person_outline, Icons.person, 'Profile', 'Profil', ProfileScreen()),
    ],
    Role.vendor => const [
      _Dest(Icons.local_shipping_outlined, Icons.local_shipping, 'Deliveries', 'Penghantaran', VendorPortalScreen()),
      _Dest(Icons.description_outlined, Icons.description, 'Invoices', 'Invois', VendorInvoicesScreen()),
      _Dest(Icons.person_outline, Icons.person, 'Profile', 'Profil', ProfileScreen()),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final dests = _dests;
    final body = IndexedStack(index: _index, children: [for (final d in dests) d.page]);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 640) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: [
                  NavigationRail(
                    selectedIndex: _index,
                    onDestinationSelected: _go,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final d in dests)
                        NavigationRailDestination(
                          icon: Icon(d.icon),
                          selectedIcon: Icon(d.selectedIcon),
                          label: Text(context.tr(d.en, d.bm)),
                        ),
                    ],
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: body),
                ],
              ),
            ),
          );
        }
        return Scaffold(
          body: body,
          bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _go,
            destinations: [
              for (final d in dests)
                NavigationDestination(
                  icon: Icon(d.icon),
                  selectedIcon: Icon(d.selectedIcon),
                  label: context.tr(d.en, d.bm),
                ),
            ],
          ),
        );
      },
    );
  }
}
