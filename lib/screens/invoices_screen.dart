import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/bill_actions.dart';
import '../widgets/common.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Invoice> _filtered(List<Invoice> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where((invoice) =>
            invoice.invoiceNo.toLowerCase().contains(q) ||
            invoice.customerName.toLowerCase().contains(q) ||
            invoice.customerPhone.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final invoices = _filtered(state.recentInvoices);
    final total =
        invoices.fold<double>(0, (sum, invoice) => sum + invoice.total);
    final hasQuery = _query.trim().isNotEmpty;

    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, pageConstraints) {
            final compact = pageConstraints.maxWidth < 720;
            return FixedHeaderPage(
              compact: compact,
              header: PageHeader(
                leading: AppNavButton(onBack: widget.onBack),
                title: 'Invoices',
                subtitle:
                    'Search past bills, reprint a receipt or edit a saved bill',
              ),
              body: AppCard(
                padding: EdgeInsets.all(compact ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final summary = StatusPill(
                          label:
                              '${invoices.length} bill${invoices.length == 1 ? '' : 's'} · ${formatMoney(total)}',
                          icon: Icons.receipt_long_outlined,
                        );
                        final search = AppSearchField(
                          key: const ValueKey('invoices-search-field'),
                          controller: _searchController,
                          hintText: 'Search bill number, customer or phone...',
                          onChanged: (value) => setState(() => _query = value),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        );
                        if (constraints.maxWidth < 560) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              search,
                              const SizedBox(height: 10),
                              summary,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 12),
                            summary,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    if (invoices.isEmpty)
                      EmptyHint(
                        icon: state.recentInvoices.isEmpty
                            ? Icons.receipt_long_outlined
                            : Icons.search_off_rounded,
                        title: state.recentInvoices.isEmpty
                            ? 'No bills yet'
                            : 'No bills found',
                        message: state.recentInvoices.isEmpty
                            ? 'Create a bill from New Bill. Saved bills appear here for reprinting and editing.'
                            : hasQuery
                                ? 'Try a different bill number, customer name or phone number.'
                                : 'Saved bills will appear here.',
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < invoices.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            InvoiceTile(invoice: invoices[i]),
                          ],
                        ],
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
