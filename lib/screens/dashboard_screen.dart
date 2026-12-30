import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/bill_actions.dart';
import '../widgets/charts.dart';
import '../widgets/common.dart';
import '../widgets/stat_card.dart';

final NumberFormat _countFormat = NumberFormat('#,##0', 'en_IN');

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.onOpenSection});

  /// Opens one of the app sections: 1 New Bill, 2 Customers,
  /// 3 Customised Bill, 4 Inward, 5 Stock, 6 Invoices.
  final ValueChanged<int>? onOpenSection;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  SalesRange _range = SalesRange.thirtyDays;

  Future<void> _refresh(BuildContext context) async {
    try {
      await context.read<AppState>().refreshAll();
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Refresh failed: $e', isError: true);
      }
    }
  }

  String _todaySalesBadge(AppState state) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    var yesterdaySales = 0.0;
    for (final invoice in state.recentInvoices) {
      final created = invoice.createdAt;
      if (created == null) continue;
      final date = DateTime(created.year, created.month, created.day);
      if (date == yesterday) yesterdaySales += invoice.total;
    }
    if (yesterdaySales > 0) {
      final pct =
          (state.stats.todaySales - yesterdaySales) / yesterdaySales * 100;
      final sign = pct >= 0 ? '+' : '';
      return '$sign${pct.toStringAsFixed(1)}%';
    }
    if (state.stats.todayBills > 0) {
      return '${state.stats.todayBills} bills today';
    }
    return 'Live today';
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final stats = state.stats;
    final invoices = state.recentInvoices;

    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, pageConstraints) {
            final width = pageConstraints.maxWidth;
            final compact = width < 720;
            final hPad = width < 420 ? 14.0 : (compact ? 16.0 : 28.0);
            final cardCompact = compact || width < 1000;
            final gap = compact ? 14.0 : 18.0;

            final withPhone =
                state.customers.where((c) => c.phone.trim().isNotEmpty).length;
            final cards = [
              KpiCard(
                icon: Icons.medication_outlined,
                label: 'Total Tablets',
                value: _countFormat.format(stats.totalTablets),
                tone: kpiMintTone,
                badge: '${state.products.length} products',
                compact: cardCompact,
              ),
              KpiCard(
                icon: Icons.shopping_cart_outlined,
                label: "Today's Sales",
                value: formatMoney(stats.todaySales),
                tone: kpiBlueTone,
                badge: _todaySalesBadge(state),
                compact: cardCompact,
              ),
              KpiCard(
                icon: Icons.toll_outlined,
                label: 'Total Earnings',
                value: formatMoney(stats.totalEarnings),
                tone: kpiPurpleTone,
                badge: '${stats.totalBills} bills',
                compact: cardCompact,
              ),
              KpiCard(
                icon: Icons.groups_outlined,
                label: 'Total Customers',
                value: _countFormat.format(state.customers.length),
                tone: kpiOrangeTone,
                badge: '$withPhone with phone',
                compact: cardCompact,
              ),
            ];

            final salesPoints = buildSalesPoints(invoices, _range);
            final breakdown = buildCategoryBreakdown(
              sales: state.categorySales,
              products: state.products,
            );
            final salesCard = _SalesOverviewCard(
              compact: compact,
              range: _range,
              points: salesPoints,
              onRangeChanged: (range) => setState(() => _range = range),
            );
            final categoryCard = _CategoryCard(
              compact: compact,
              breakdown: breakdown,
            );

            final content = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StatsGrid(gap: gap, children: cards),
                SizedBox(height: gap),
                if (compact) ...[
                  salesCard,
                  SizedBox(height: gap),
                  categoryCard,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: salesCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 4, child: categoryCard),
                    ],
                  ),
                SizedBox(height: gap + 4),
                _QuickActions(
                  compact: compact,
                  onOpenSection: widget.onOpenSection,
                ),
                SizedBox(height: gap + 4),
                _RecentBillsCard(
                  invoices: invoices.take(4).toList(),
                  onViewAll: widget.onOpenSection == null
                      ? null
                      : () => widget.onOpenSection!(6),
                ),
              ],
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _MobileHeader(hPad: hPad),
                  Expanded(
                    child: RefreshIndicator(
                      color: AppColors.primary,
                      onRefresh: () => _refresh(context),
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 28),
                        child: content,
                      ),
                    ),
                  ),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 16),
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1180),
                      child: const SizedBox(
                        width: double.infinity,
                        child: _DesktopHeader(),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    color: AppColors.primary,
                    onRefresh: () => _refresh(context),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 32),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1180),
                          child:
                              SizedBox(width: double.infinity, child: content),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MobileHeader extends StatelessWidget {
  const _MobileHeader({required this.hPad});

  final double hPad;

  @override
  Widget build(BuildContext context) {
    final hasDrawer = Scaffold.maybeOf(context)?.hasDrawer ?? false;
    return Container(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (hasDrawer) ...[
            IconButton(
              tooltip: 'Open menu',
              onPressed: () => Scaffold.of(context).openDrawer(),
              icon: const Icon(Icons.menu_rounded,
                  size: 23, color: AppColors.text),
              style: IconButton.styleFrom(
                backgroundColor: const Color(0xFFF4F9F9),
                minimumSize: const Size(40, 40),
                padding: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          const BrandLogo(size: 40, borderRadius: 13),
          const SizedBox(width: 10),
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
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                    letterSpacing: -0.4,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  context.watch<AppState>().store?.medicalName ??
                      'Medical Billing Application',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () =>
                showAppMessage(context, 'No new notifications right now'),
            icon: const Icon(Icons.notifications_none_rounded,
                size: 22, color: AppColors.primaryDark),
            style: IconButton.styleFrom(
              backgroundColor: AppColors.primaryLight,
              minimumSize: const Size(40, 40),
              padding: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopHeader extends StatelessWidget {
  const _DesktopHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Dashboard',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: AppColors.text,
                  letterSpacing: -0.6,
                  height: 1.15,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Overview of sales, stock and billing',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.calendar_today_outlined,
                  size: 16, color: AppColors.primary),
              const SizedBox(width: 8),
              Text(
                DateFormat('dd MMM yyyy').format(DateTime.now()),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more_rounded,
                  size: 18, color: AppColors.secondary),
            ],
          ),
        ),
      ],
    );
  }
}

/// KPI cards laid out as equal tiles: 2 per row on phones/tablets
/// (a 2 x 2 block like the design), 4 in a row on wide screens.
class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.gap, required this.children});

  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        var columns = available < 900 ? 2 : 4;
        if (columns > children.length) columns = children.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var start = 0; start < children.length; start += columns) ...[
              if (start > 0) SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var j = 0; j < columns; j++) ...[
                      if (j > 0) SizedBox(width: gap),
                      Expanded(
                        child: start + j < children.length
                            ? children[start + j]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _SalesOverviewCard extends StatelessWidget {
  const _SalesOverviewCard({
    required this.compact,
    required this.range,
    required this.points,
    required this.onRangeChanged,
  });

  final bool compact;
  final SalesRange range;
  final List<ChartPoint> points;
  final ValueChanged<SalesRange> onRangeChanged;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.all(compact ? 16 : 18),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // The card sits in a 5/9 split column on medium widths, so the
          // full segmented range selector only fits when there is room.
          final menuSelector = compact || constraints.maxWidth < 420;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const SoftIconBox(
                    icon: Icons.bar_chart_rounded,
                    size: 32,
                    iconSize: 17,
                    radius: 10,
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'Sales Overview',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _RangeSelector(
                    compact: menuSelector,
                    range: range,
                    onChanged: onRangeChanged,
                  ),
                ],
              ),
              SizedBox(height: compact ? 14 : 16),
              if (compact)
                SalesLineChart(points: points, height: 190)
              else
                SalesBarChart(points: points, height: 226),
            ],
          );
        },
      ),
    );
  }
}

class _RangeSelector extends StatelessWidget {
  const _RangeSelector({
    required this.compact,
    required this.range,
    required this.onChanged,
  });

  final bool compact;
  final SalesRange range;
  final ValueChanged<SalesRange> onChanged;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return PopupMenuButton<SalesRange>(
        tooltip: 'Sales range',
        initialValue: range,
        onSelected: onChanged,
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        itemBuilder: (_) => [
          for (final option in SalesRange.values)
            PopupMenuItem(
              value: option,
              child: Text(
                option.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight:
                      option == range ? FontWeight.w800 : FontWeight.w500,
                  color:
                      option == range ? AppColors.primaryDark : AppColors.text,
                ),
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                range.label,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.text,
                ),
              ),
              const SizedBox(width: 2),
              const Icon(Icons.expand_more_rounded,
                  size: 16, color: AppColors.secondary),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F8F8),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final option in SalesRange.values)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(option),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: option == range ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: option == range
                        ? const [
                            BoxShadow(
                              color: Color(0x140F172A),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: option == range
                          ? AppColors.primaryDark
                          : AppColors.secondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({required this.compact, required this.breakdown});

  final bool compact;
  final CategoryBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final title = breakdown.isEmpty
        ? 'Sales by Category'
        : breakdown.isSales
            ? 'Sales by Category'
            : breakdown.isCountFallback
                ? 'Tablets by Category'
                : 'Stock by Category';
    return AppCard(
      padding: EdgeInsets.all(compact ? 16 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(title),
          SizedBox(height: compact ? 12 : 14),
          if (breakdown.isEmpty)
            const EmptyHint(
              icon: Icons.pie_chart_outline_rounded,
              title: 'No category data',
              message:
                  'Add tablets or create a bill to see the category split.',
            )
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final stacked = constraints.maxWidth < 400;
                final donut = Center(
                  child: CategoryDonut(
                    breakdown: breakdown,
                    size: stacked ? 150 : 158,
                    strokeWidth: 19,
                  ),
                );
                final legend = CategoryLegend(
                  slices: breakdown.slices,
                  total: breakdown.total,
                );
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      donut,
                      const SizedBox(height: 12),
                      legend,
                    ],
                  );
                }
                return Row(
                  children: [
                    donut,
                    const SizedBox(width: 14),
                    Expanded(child: legend),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _QuickActionData {
  const _QuickActionData({
    required this.label,
    required this.icon,
    required this.tone,
    required this.section,
  });

  final String label;
  final IconData icon;
  final KpiTone tone;
  final int section;
}

const List<_QuickActionData> _quickActions = [
  _QuickActionData(
    label: 'New Bill',
    icon: Icons.receipt_long_outlined,
    tone: kpiMintTone,
    section: 1,
  ),
  _QuickActionData(
    label: 'Customers',
    icon: Icons.groups_outlined,
    tone: kpiBlueTone,
    section: 2,
  ),
  _QuickActionData(
    label: 'Stock',
    icon: Icons.medication_outlined,
    tone: kpiPurpleTone,
    section: 5,
  ),
  _QuickActionData(
    label: 'Inward',
    icon: Icons.move_to_inbox_outlined,
    tone: kpiOrangeTone,
    section: 4,
  ),
  _QuickActionData(
    label: 'Customised Bill',
    icon: Icons.edit_note_rounded,
    tone: kpiPinkTone,
    section: 3,
  ),
];

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.compact, this.onOpenSection});

  final bool compact;
  final ValueChanged<int>? onOpenSection;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Quick Actions'),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final maxWidth = constraints.maxWidth;
            final columns = maxWidth >= 920 ? 5 : 3;
            const gap = 10.0;
            final tileWidth = (maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final action in _quickActions)
                  SizedBox(
                    width: tileWidth,
                    child: _QuickActionTile(
                      data: action,
                      height: compact ? 84 : 92,
                      onTap: onOpenSection == null
                          ? null
                          : () => onOpenSection!(action.section),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.data,
    required this.height,
    required this.onTap,
  });

  final _QuickActionData data;
  final double height;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Material(
      color: data.tone.bg,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: data.tone.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('quick-action-${data.section}'),
        onTap: onTap,
        child: SizedBox(
          height: height,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.78),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, size: 20, color: data.tone.fg),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  data.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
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

class _RecentBillsCard extends StatelessWidget {
  const _RecentBillsCard({required this.invoices, this.onViewAll});

  final List<Invoice> invoices;
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: SectionTitle(
              'Recent Bills',
              trailing: _ViewAllPill(onTap: onViewAll),
            ),
          ),
          const SizedBox(height: 4),
          if (invoices.isEmpty)
            const EmptyHint(
              icon: Icons.receipt_long_outlined,
              title: 'No bills yet',
              message:
                  'Create your first bill from New Bill. It will appear here.',
            )
          else
            for (var i = 0; i < invoices.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              InvoiceTile(invoice: invoices[i]),
            ],
        ],
      ),
    );
  }
}

class _ViewAllPill extends StatelessWidget {
  const _ViewAllPill({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(50);
    return Material(
      color: AppColors.primaryLight,
      borderRadius: radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: const Padding(
          padding: EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'View All',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
              SizedBox(width: 4),
              Icon(
                Icons.arrow_forward_rounded,
                size: 14,
                color: AppColors.primaryDark,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
