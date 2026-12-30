import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/auth/login_screen.dart';
import 'screens/customers_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/inward_screen.dart';
import 'screens/invoices_screen.dart';
import 'screens/new_bill_screen.dart';
import 'screens/stock_screen.dart';
import 'screens/templates_screen.dart';
import 'state/app_state.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

class MedicalBillingApp extends StatelessWidget {
  const MedicalBillingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ayyora – Medical Billing',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const AppShell(),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.section,
    this.sidebarLabel,
  });

  final String label;
  final String? sidebarLabel;
  final IconData icon;
  final int section;
}

const List<_NavItem> _navItems = [
  _NavItem(
    label: 'Dashboard',
    icon: Icons.grid_view_rounded,
    section: 0,
  ),
  _NavItem(
    label: 'New Bill',
    icon: Icons.receipt_long_outlined,
    section: 1,
  ),
  _NavItem(
    label: 'Invoices',
    icon: Icons.description_outlined,
    section: 6,
  ),
  _NavItem(
    label: 'Customers',
    icon: Icons.groups_outlined,
    section: 2,
  ),
  _NavItem(
    label: 'Stock / Tablets',
    icon: Icons.medication_outlined,
    section: 5,
  ),
  _NavItem(
    label: 'Inward',
    sidebarLabel: 'Inward (Bulk Add)',
    icon: Icons.move_to_inbox_outlined,
    section: 4,
  ),
  _NavItem(
    label: 'Customised Bill',
    icon: Icons.edit_note_rounded,
    section: 3,
  ),
];

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _index = 0;

  void _select(int index) {
    if (_index == index) return;
    setState(() => _index = index);
  }

  void _selectFromDrawer(int index) {
    _scaffoldKey.currentState?.closeDrawer();
    _select(index);
  }

  Widget _buildContent() {
    void back() => _select(0);
    return IndexedStack(
      index: _index,
      children: [
        DashboardScreen(onOpenSection: _select),
        NewBillScreen(onBack: back),
        CustomersScreen(onBack: back),
        TemplatesScreen(onBack: back),
        InwardScreen(onBack: back),
        StockScreen(onBack: back),
        InvoicesScreen(onBack: back),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    if (state.loading) {
      return const _SplashScreen();
    }
    if (!state.isAuthenticated) {
      if (state.error != null) {
        return _ConnectionErrorScreen(message: state.error!);
      }
      return const LoginScreen();
    }
    if (state.error != null) {
      return _ConnectionErrorScreen(message: state.error!);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        if (width >= 1100) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Row(
              children: [
                _Sidebar(selected: _index, onSelect: _select),
                Expanded(child: _buildContent()),
              ],
            ),
          );
        }
        if (width >= 720) {
          return Scaffold(
            backgroundColor: AppColors.background,
            body: Row(
              children: [
                _IconRail(selected: _index, onSelect: _select),
                Expanded(child: _buildContent()),
              ],
            ),
          );
        }
        return Scaffold(
          key: _scaffoldKey,
          backgroundColor: AppColors.background,
          drawer: _AppDrawer(
            selected: _index,
            onSelect: _selectFromDrawer,
          ),
          body: _buildContent(),
        );
      },
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 252,
      decoration: const BoxDecoration(
        color: Color(0xFFFBFEFE),
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 26, 18, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: _BrandHeader(logoSize: 46),
              ),
              const SizedBox(height: 28),
              for (final item in _navItems) ...[
                _SidebarItem(
                  item: item,
                  selected: selected == item.section,
                  onTap: () => onSelect(item.section),
                ),
                const SizedBox(height: 6),
              ],
              const SizedBox(height: 18),
              const _StoreCard(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Store identity card with the store's indexing code and the logout button.
class _StoreCard extends StatelessWidget {
  const _StoreCard();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final store = state.store;
    if (store == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F9FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.storefront_rounded,
              size: 18,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  store.medicalName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Store Code: ${store.storeCode}',
                  key: const ValueKey('store-code-label'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryDark,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const ValueKey('sidebar-logout'),
            tooltip: 'Logout',
            onPressed: () => context.read<AppState>().logout(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            color: AppColors.secondary,
            visualDensity: VisualDensity.compact,
            style: IconButton.styleFrom(
              minimumSize: const Size(36, 36),
              padding: EdgeInsets.zero,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader({required this.logoSize});

  final double logoSize;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppState>().store;
    return Row(
      children: [
        BrandLogo(size: logoSize),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Ayyora',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  letterSpacing: -0.6,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                store?.medicalName ?? 'Medical Billing Application',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Container(
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: radius,
        boxShadow: selected
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey('sidebar-nav-${item.section}'),
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                Icon(
                  item.icon,
                  size: 19,
                  color: selected ? Colors.white : const Color(0xFF64748B),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    item.sidebarLabel ?? item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? Colors.white
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _IconRail extends StatelessWidget {
  const _IconRail({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppState>().store;
    return Container(
      width: 82,
      decoration: const BoxDecoration(
        color: Color(0xFFFBFEFE),
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            children: [
              const BrandLogo(size: 42),
              if (store != null) ...[
                const SizedBox(height: 7),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Tooltip(
                    message: 'Store Code: ${store.storeCode}',
                    child: Text(
                      store.storeCode,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 18),
              for (final item in _navItems)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(vertical: 4, horizontal: 14),
                  child: Tooltip(
                    message: item.label,
                    child: Material(
                      color: selected == item.section
                          ? AppColors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('rail-nav-${item.section}'),
                        onTap: () => onSelect(item.section),
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Icon(
                            item.icon,
                            size: 21,
                            color: selected == item.section
                                ? Colors.white
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 14),
                child: Tooltip(
                  message: 'Logout',
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: const ValueKey('rail-logout'),
                      onTap: () => context.read<AppState>().logout(),
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(
                          Icons.logout_rounded,
                          size: 20,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Drawer(
      width: 286,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(24)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: _BrandHeader(logoSize: 44),
              ),
              const SizedBox(height: 24),
              for (final item in _navItems) ...[
                _DrawerItem(
                  item: item,
                  selected: selected == item.section,
                  onTap: () => onSelect(item.section),
                ),
                const SizedBox(height: 4),
              ],
              const SizedBox(height: 16),
              const _StoreCard(),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  const _DrawerItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(14);
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('drawer-nav-${item.section}'),
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(
                item.icon,
                size: 19,
                color: selected ? Colors.white : const Color(0xFF64748B),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  item.sidebarLabel ?? item.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w600,
                    color:
                        selected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    final store = context.watch<AppState>().store;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandLogo(size: 72),
              const SizedBox(height: 22),
              const Text(
                'Ayyora',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                store == null
                    ? 'Connecting to the billing API...'
                    : 'Loading ${store.medicalName}...',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: 200,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(50),
                  child: const LinearProgressIndicator(
                    minHeight: 5,
                    color: AppColors.primary,
                    backgroundColor: AppColors.primaryLight,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ConnectionErrorScreen extends StatelessWidget {
  const _ConnectionErrorScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: AppCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      SoftIconBox(
                        icon: Icons.cloud_off_rounded,
                        color: AppColors.danger,
                        circle: true,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'API connection failed',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 240),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        message,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: Color(0xFF475569),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Check your internet connection and the API URL in '
                    'lib/config/api_config.dart (or the API_BASE_URL '
                    '--dart-define). The API runs on Netlify Functions and '
                    'connects to its Postgres database through DATABASE_URL. '
                    'The app creates the tables and indexes on the first '
                    'successful connection.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.5,
                      color: AppColors.secondary,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: () => context.read<AppState>().retry(),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Retry connection'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
