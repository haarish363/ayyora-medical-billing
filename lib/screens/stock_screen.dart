import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/excel_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/stock_utils.dart';
import '../widgets/common.dart';

enum _StockFilter { all, low, near }

class StockScreen extends StatefulWidget {
  const StockScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  static const int _pageSize = 5;

  final TextEditingController _searchController = TextEditingController();
  String _query = '';
  _StockFilter _filter = _StockFilter.all;
  int _page = 1;
  final Set<int> _selected = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _applyFilters(List<Product> all) {
    final q = _query.trim().toLowerCase();
    return all.where((product) {
      final matchesQuery = q.isEmpty ||
          product.name.toLowerCase().contains(q) ||
          (product.code.isNotEmpty && product.code.toLowerCase().contains(q));
      if (!matchesQuery) return false;
      switch (_filter) {
        case _StockFilter.all:
          return true;
        case _StockFilter.low:
          return isLowStock(product);
        case _StockFilter.near:
          return isNearExpiry(product);
      }
    }).toList();
  }

  Future<void> _exportStock(BuildContext context, List<Product> rows) async {
    if (rows.isEmpty) {
      showAppMessage(context, 'No tablets to export', isError: true);
      return;
    }
    try {
      final bytes = ExcelService.buildStockExport(rows);
      final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save stock list',
        fileName: 'stock_$stamp.xlsx',
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (uri == null) return;
      String target;
      try {
        target = uri.toFilePath();
      } catch (_) {
        target = uri.toString();
      }
      if (context.mounted) {
        showAppMessage(context, 'Stock exported to $target');
      }
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not export stock: $e', isError: true);
      }
    }
  }

  Future<void> _openEditor(BuildContext context, {Product? product}) async {
    final state = context.read<AppState>();
    final draft = await showDialog<_ProductDraft>(
      context: context,
      builder: (_) => _ProductDialog(product: product),
    );
    if (draft == null) return;
    try {
      if (product == null) {
        await state.addProduct(
          name: draft.name,
          code: draft.code,
          batch: draft.batch,
          hsn: draft.hsn,
          gst: draft.gst,
          price: draft.price,
          stock: draft.stock,
          expiry: draft.expiry,
        );
      } else {
        await state.updateProduct(
          id: product.id,
          name: draft.name,
          code: draft.code,
          batch: draft.batch,
          hsn: draft.hsn,
          gst: draft.gst,
          price: draft.price,
          stock: draft.stock,
          expiry: draft.expiry,
        );
      }
      if (!context.mounted) return;
      if (product == null) {
        setState(() {
          _filter = _StockFilter.all;
          _page = 1;
        });
      }
      showAppMessage(
        context,
        product == null ? 'Tablet added to stock' : 'Tablet updated',
      );
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not save tablet: $e', isError: true);
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, Product product) async {
    final state = context.read<AppState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete tablet?'),
        content: Text(
          '${product.name} will be removed from stock. Old bills are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await state.deleteProduct(product.id);
      if (!context.mounted) return;
      setState(() => _selected.remove(product.id));
      showAppMessage(context, 'Tablet deleted');
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not delete tablet: $e', isError: true);
      }
    }
  }

  void _toggleSelected(Product product, bool selected) {
    setState(() {
      if (selected) {
        _selected.add(product.id);
      } else {
        _selected.remove(product.id);
      }
    });
  }

  void _togglePageSelection(List<Product> visible, bool selected) {
    setState(() {
      for (final product in visible) {
        if (selected) {
          _selected.add(product.id);
        } else {
          _selected.remove(product.id);
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, pageConstraints) {
            final compact = pageConstraints.maxWidth < 720;
            final products = state.products;
            final lowCount = products.where(isLowStock).length;
            final nearCount = products.where(isNearExpiry).length;
            final filtered = _applyFilters(products);
            final total = filtered.length;
            final totalPages =
                total == 0 ? 1 : ((total + _pageSize - 1) ~/ _pageSize);
            final pageNo = _page.clamp(1, totalPages);
            final start = (pageNo - 1) * _pageSize;
            final visible = filtered.skip(start).take(_pageSize).toList();
            final allSelected = visible.isNotEmpty &&
                visible.every((product) => _selected.contains(product.id));

            final showingText = total == 0
                ? 'Showing 0 of 0'
                : 'Showing ${start + 1} – ${start + visible.length} of $total';

            return FixedHeaderPage(
              compact: compact,
              header: PageHeader(
                leading: AppNavButton(onBack: widget.onBack),
                title: 'Stock / Tablets',
                subtitle: 'Manage your tablet stock, prices and expiry dates',
                actions: [
                  OutlinedButton.icon(
                    onPressed: filtered.isEmpty
                        ? null
                        : () => _exportStock(context, filtered),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Export'),
                  ),
                  FilledButton.icon(
                    onPressed: () => _openEditor(context),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('Add Tablet'),
                  ),
                ],
              ),
              body: AppCard(
                padding: EdgeInsets.all(compact ? 12 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSearchField(
                      key: const ValueKey('stock-search-field'),
                      controller: _searchController,
                      hintText: 'Search tablet by name or code...',
                      onChanged: (value) => setState(() {
                        _query = value;
                        _page = 1;
                      }),
                      onClear: () {
                        _searchController.clear();
                        setState(() {
                          _query = '';
                          _page = 1;
                        });
                      },
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _StockFilterChip(
                          label: 'All (${products.length})',
                          selected: _filter == _StockFilter.all,
                          onTap: () => setState(() {
                            _filter = _StockFilter.all;
                            _page = 1;
                          }),
                        ),
                        _StockFilterChip(
                          label: 'Low Stock ($lowCount)',
                          selected: _filter == _StockFilter.low,
                          onTap: () => setState(() {
                            _filter = _StockFilter.low;
                            _page = 1;
                          }),
                        ),
                        _StockFilterChip(
                          label: 'Near Expiry ($nearCount)',
                          selected: _filter == _StockFilter.near,
                          onTap: () => setState(() {
                            _filter = _StockFilter.near;
                            _page = 1;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (filtered.isEmpty)
                      EmptyHint(
                        icon: Icons.medication_outlined,
                        title: products.isEmpty
                            ? 'No tablets in stock'
                            : 'No tablets found',
                        message: products.isEmpty
                            ? 'Add a tablet or upload an inward Excel sheet to build your stock.'
                            : _filter == _StockFilter.low
                                ? 'No tablets are running low right now.'
                                : _filter == _StockFilter.near
                                    ? 'No tablets are expiring in the next 90 days.'
                                    : 'Try a different tablet name or code.',
                      )
                    else
                      LayoutBuilder(
                        builder: (context, tableConstraints) {
                          if (tableConstraints.maxWidth < 700) {
                            return _StockCardList(
                              products: visible,
                              selected: _selected,
                              onSelect: _toggleSelected,
                              onEdit: (product) => _openEditor(
                                context,
                                product: product,
                              ),
                              onDelete: (product) =>
                                  _confirmDelete(context, product),
                            );
                          }
                          return _StockTable(
                            products: visible,
                            selected: _selected,
                            allSelected: allSelected,
                            onSelectAll: (value) =>
                                _togglePageSelection(visible, value),
                            onSelect: _toggleSelected,
                            onEdit: (product) =>
                                _openEditor(context, product: product),
                            onDelete: (product) =>
                                _confirmDelete(context, product),
                          );
                        },
                      ),
                    const SizedBox(height: 12),
                    _PaginationBar(
                      showingText: showingText,
                      page: pageNo,
                      totalPages: totalPages,
                      onPage: (next) => setState(() => _page = next),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StockFilterChip extends StatelessWidget {
  const _StockFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(50);
    return Material(
      color: selected ? AppColors.primary : const Color(0xFFF2F8F8),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: radius,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF475569),
            ),
          ),
        ),
      ),
    );
  }
}

class _SmallCheckbox extends StatelessWidget {
  const _SmallCheckbox({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Checkbox(
        value: value,
        onChanged: (next) => onChanged(next ?? false),
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: const VisualDensity(horizontal: -4, vertical: -4),
      ),
    );
  }
}

class _StockTable extends StatelessWidget {
  const _StockTable({
    required this.products,
    required this.selected,
    required this.allSelected,
    required this.onSelectAll,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Product> products;
  final Set<int> selected;
  final bool allSelected;
  final ValueChanged<bool> onSelectAll;
  final void Function(Product product, bool selected) onSelect;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onDelete;

  static const TextStyle _headerStyle = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    color: AppColors.secondary,
    letterSpacing: 0.4,
  );

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: 1040,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F8F8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 34,
                    child: _SmallCheckbox(
                      value: allSelected,
                      onChanged: onSelectAll,
                    ),
                  ),
                  const Expanded(
                    flex: 4,
                    child: Text('TABLET NAME', style: _headerStyle),
                  ),
                  const Expanded(
                    flex: 2,
                    child: Text('CODE', style: _headerStyle),
                  ),
                  const Expanded(
                    flex: 2,
                    child: Text('BATCH', style: _headerStyle),
                  ),
                  const Expanded(
                    flex: 2,
                    child: Text('HSN', style: _headerStyle),
                  ),
                  const Expanded(
                    flex: 2,
                    child: Text(
                      'PRICE (₹)',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  const Expanded(
                    flex: 1,
                    child: Text(
                      'GST',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  const Expanded(
                    flex: 1,
                    child: Text(
                      'STOCK',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  const Expanded(
                    flex: 2,
                    child: Text(
                      'EXPIRY',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  const SizedBox(
                    width: 76,
                    child: Text(
                      'ACTIONS',
                      textAlign: TextAlign.center,
                      style: _headerStyle,
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < products.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _StockTableRow(
                product: products[i],
                selected: selected.contains(products[i].id),
                onSelect: (value) => onSelect(products[i], value),
                onEdit: () => onEdit(products[i]),
                onDelete: () => onDelete(products[i]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StockTableRow extends StatelessWidget {
  const _StockTableRow({
    required this.product,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final Product product;
  final bool selected;
  final ValueChanged<bool> onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final low = isLowStock(product);
    final near = isNearExpiry(product);
    return Container(
      color: selected
          ? AppColors.primary.withValues(alpha: 0.035)
          : Colors.transparent,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: _SmallCheckbox(value: selected, onChanged: onSelect),
          ),
          Expanded(
            flex: 4,
            child: Text(
              product.name,
              softWrap: true,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
                height: 1.3,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.code.isEmpty ? '—' : product.code,
              softWrap: true,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF475569),
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.batch.isEmpty ? '–' : product.batch,
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.secondary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.hsn.isEmpty ? '–' : product.hsn,
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.secondary,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMoney(product.price),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatPercent(product.gst),
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.secondary,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${product.stock}',
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: low ? AppColors.danger : AppColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatExpiryDisplay(product.expiry),
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: near ? AppColors.warning : AppColors.secondary,
              ),
            ),
          ),
          SizedBox(
            width: 76,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _RowIconButton(
                  tooltip: 'Edit tablet',
                  icon: Icons.edit_outlined,
                  color: AppColors.primaryDark,
                  onPressed: onEdit,
                ),
                _RowIconButton(
                  tooltip: 'Delete tablet',
                  icon: Icons.delete_outline_rounded,
                  color: const Color(0xFF8A99A3),
                  onPressed: onDelete,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RowIconButton extends StatelessWidget {
  const _RowIconButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: color),
      style: IconButton.styleFrom(
        minimumSize: const Size(32, 32),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );
  }
}

class _StockCardList extends StatelessWidget {
  const _StockCardList({
    required this.products,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final List<Product> products;
  final Set<int> selected;
  final void Function(Product product, bool selected) onSelect;
  final ValueChanged<Product> onEdit;
  final ValueChanged<Product> onDelete;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < products.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _StockCardRow(
            product: products[i],
            selected: selected.contains(products[i].id),
            onSelect: (value) => onSelect(products[i], value),
            onEdit: () => onEdit(products[i]),
            onDelete: () => onDelete(products[i]),
          ),
        ],
      ],
    );
  }
}

class _StockCardRow extends StatelessWidget {
  const _StockCardRow({
    required this.product,
    required this.selected,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final Product product;
  final bool selected;
  final ValueChanged<bool> onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final low = isLowStock(product);
    final near = isNearExpiry(product);
    final meta = [
      if (product.code.isNotEmpty) 'Code ${product.code}',
      if (product.batch.isNotEmpty) 'Batch ${product.batch}',
      if (product.hsn.isNotEmpty) 'HSN ${product.hsn}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: _SmallCheckbox(value: selected, onChanged: onSelect),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _MiniPill(
                      label: formatMoney(product.price),
                      color: AppColors.primaryDark,
                    ),
                    _MiniPill(
                      label: 'GST ${formatPercent(product.gst)}',
                      color: AppColors.secondary,
                    ),
                    _MiniPill(
                      label: 'Stock ${product.stock}',
                      color: low ? AppColors.danger : AppColors.primaryDark,
                    ),
                    _MiniPill(
                      icon: Icons.event_outlined,
                      label: formatExpiryDisplay(product.expiry),
                      color: near ? AppColors.warning : AppColors.secondary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RowIconButton(
                tooltip: 'Edit tablet',
                icon: Icons.edit_outlined,
                color: AppColors.primaryDark,
                onPressed: onEdit,
              ),
              const SizedBox(height: 4),
              _RowIconButton(
                tooltip: 'Delete tablet',
                icon: Icons.delete_outline_rounded,
                color: const Color(0xFF8A99A3),
                onPressed: onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaginationBar extends StatelessWidget {
  const _PaginationBar({
    required this.showingText,
    required this.page,
    required this.totalPages,
    required this.onPage,
  });

  final String showingText;
  final int page;
  final int totalPages;
  final ValueChanged<int> onPage;

  List<int?> _pageItems() {
    if (totalPages <= 7) {
      return [for (var i = 1; i <= totalPages; i++) i];
    }
    final items = <int?>[1];
    var start = page - 1;
    var end = page + 1;
    if (page <= 3) {
      start = 2;
      end = 4;
    }
    if (page >= totalPages - 2) {
      start = totalPages - 3;
      end = totalPages - 1;
    }
    if (start > 2) items.add(null);
    for (var i = start; i <= end; i++) {
      if (i > 1 && i < totalPages) items.add(i);
    }
    if (end < totalPages - 1) items.add(null);
    items.add(totalPages);
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _PageArrow(
          icon: Icons.chevron_left_rounded,
          tooltip: 'Previous page',
          enabled: page > 1,
          onTap: () => onPage(page - 1),
        ),
        const SizedBox(width: 4),
        for (final item in _pageItems())
          if (item == null)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '…',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: _PageButton(
                number: item,
                selected: item == page,
                onTap: () => onPage(item),
              ),
            ),
        const SizedBox(width: 4),
        _PageArrow(
          icon: Icons.chevron_right_rounded,
          tooltip: 'Next page',
          enabled: page < totalPages,
          onTap: () => onPage(page + 1),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 540) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                showingText,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(height: 8),
              controls,
            ],
          );
        }
        return Row(
          children: [
            Expanded(
              child: Text(
                showingText,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.secondary,
                ),
              ),
            ),
            controls,
          ],
        );
      },
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.number,
    required this.selected,
    required this.onTap,
  });

  final int number;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 30,
          height: 30,
          child: Center(
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : const Color(0xFF475569),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PageArrow extends StatelessWidget {
  const _PageArrow({
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 20,
              color: enabled ? const Color(0xFF475569) : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductDraft {
  const _ProductDraft({
    required this.name,
    required this.code,
    required this.batch,
    required this.hsn,
    required this.gst,
    required this.price,
    required this.stock,
    this.expiry,
  });

  final String name;
  final String code;
  final String batch;
  final String hsn;
  final double gst;
  final double price;
  final int stock;
  final String? expiry;
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({this.product});

  final Product? product;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _code;
  late final TextEditingController _batch;
  late final TextEditingController _hsn;
  late final TextEditingController _gst;
  late final TextEditingController _price;
  late final TextEditingController _stock;
  late final TextEditingController _expiry;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _code = TextEditingController(text: product?.code ?? '');
    _batch = TextEditingController(text: product?.batch ?? '');
    _hsn = TextEditingController(text: product?.hsn ?? '');
    final gst = product?.gst ?? 0;
    _gst = TextEditingController(
      text: gst == 0
          ? ''
          : gst == gst.roundToDouble()
              ? gst.toStringAsFixed(0)
              : gst
                  .toStringAsFixed(2)
                  .replaceFirst(RegExp(r'0+$'), '')
                  .replaceFirst(RegExp(r'\.$'), ''),
    );
    final price = product?.price ?? 0;
    _price = TextEditingController(
      text: price == price.roundToDouble()
          ? price.toStringAsFixed(0)
          : price.toStringAsFixed(2),
    );
    _stock = TextEditingController(text: '${product?.stock ?? 0}');
    _expiry = TextEditingController(text: product?.expiry ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _batch.dispose();
    _hsn.dispose();
    _gst.dispose();
    _price.dispose();
    _stock.dispose();
    _expiry.dispose();
    super.dispose();
  }

  void _save() {
    if (_formKey.currentState?.validate() != true) return;
    Navigator.pop(
      context,
      _ProductDraft(
        name: _name.text.trim(),
        code: _code.text.trim(),
        batch: _batch.text.trim(),
        hsn: _hsn.text.trim(),
        gst: double.tryParse(_gst.text.trim()) ?? 0,
        price: double.tryParse(_price.text.trim()) ?? 0,
        stock: int.tryParse(_stock.text.trim()) ?? 0,
        expiry: _expiry.text.trim().isEmpty ? null : _expiry.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.product != null;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(editing ? 'Edit Tablet' : 'Add Tablet'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                TextFormField(
                  key: const ValueKey('product-name-field'),
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Tablet name *',
                    hintText: 'Example: Amlodipine 5mg',
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Enter the tablet name'
                      : null,
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = SizedBox(width: 12);
                    final codeField = TextFormField(
                      key: const ValueKey('product-code-field'),
                      controller: _code,
                      decoration: const InputDecoration(
                        labelText: 'Tablet code',
                        hintText: 'MED009',
                      ),
                    );
                    final batchField = TextFormField(
                      key: const ValueKey('product-batch-field'),
                      controller: _batch,
                      decoration: const InputDecoration(
                        labelText: 'Batch',
                        hintText: 'BT94467',
                      ),
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        children: [
                          codeField,
                          const SizedBox(height: 12),
                          batchField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: codeField),
                        gap,
                        Expanded(child: batchField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = SizedBox(width: 12);
                    final hsnField = TextFormField(
                      key: const ValueKey('product-hsn-field'),
                      controller: _hsn,
                      textCapitalization: TextCapitalization.characters,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                            RegExp(r'[0-9A-Za-z]')),
                        LengthLimitingTextInputFormatter(16),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'HSN / SAC',
                        hintText: '30049099',
                      ),
                    );
                    final gstField = TextFormField(
                      key: const ValueKey('product-gst-field'),
                      controller: _gst,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'GST %',
                        hintText: '5',
                      ),
                      validator: (value) {
                        final text = value?.trim() ?? '';
                        if (text.isEmpty) return null;
                        final parsed = double.tryParse(text);
                        if (parsed == null || parsed < 0 || parsed > 100) {
                          return 'Enter GST between 0 and 100';
                        }
                        return null;
                      },
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        children: [
                          hsnField,
                          const SizedBox(height: 12),
                          gstField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: hsnField),
                        gap,
                        Expanded(child: gstField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    const gap = SizedBox(width: 12);
                    final priceField = TextFormField(
                      key: const ValueKey('product-price-field'),
                      controller: _price,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Price (₹) *',
                      ),
                      validator: (value) {
                        final parsed = double.tryParse(value?.trim() ?? '');
                        if (parsed == null || parsed < 0) {
                          return 'Enter a valid price';
                        }
                        return null;
                      },
                    );
                    final stockField = TextFormField(
                      key: const ValueKey('product-stock-field'),
                      controller: _stock,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Stock *',
                      ),
                      validator: (value) {
                        final parsed = int.tryParse(value?.trim() ?? '');
                        if (parsed == null || parsed < 0) {
                          return 'Enter a valid stock';
                        }
                        return null;
                      },
                    );
                    if (constraints.maxWidth < 340) {
                      return Column(
                        children: [
                          priceField,
                          const SizedBox(height: 12),
                          stockField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: priceField),
                        gap,
                        Expanded(child: stockField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('product-expiry-field'),
                  controller: _expiry,
                  decoration: const InputDecoration(
                    labelText: 'Expiry',
                    hintText: 'YYYY-MM-DD',
                    suffixIcon: Icon(Icons.event_outlined, size: 18),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
