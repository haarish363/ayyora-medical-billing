import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../screens/new_bill_screen.dart';
import '../services/print_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import 'bill_receipt_view.dart';
import 'common.dart';

Future<void> previewInvoice(BuildContext context, Invoice invoice) async {
  final state = context.read<AppState>();
  final SavedInvoice saved;
  try {
    saved = await state.invoiceById(invoice.id);
  } catch (e) {
    if (context.mounted) {
      showAppMessage(context, 'Could not open bill: $e', isError: true);
    }
    return;
  }
  if (!context.mounted) return;
  await showBillPreviewDialog(
    context,
    saved: saved,
    template: state.templateById(invoice.templateId),
    onEdit: () => editInvoice(context, invoice),
    onPrint: () => PrintService.printReceipt(
      saved,
      state.templateById(invoice.templateId),
    ),
  );
}

Future<void> reprintInvoice(BuildContext context, Invoice invoice) async {
  final state = context.read<AppState>();
  try {
    final saved = await state.invoiceById(invoice.id);
    await PrintService.printReceipt(
      saved,
      state.templateById(invoice.templateId),
    );
  } catch (e) {
    if (context.mounted) {
      showAppMessage(context, 'Could not print: $e', isError: true);
    }
  }
}

Future<void> editInvoice(BuildContext context, Invoice invoice) async {
  final state = context.read<AppState>();
  final SavedInvoice saved;
  try {
    saved = await state.invoiceById(invoice.id);
  } catch (e) {
    if (context.mounted) {
      showAppMessage(context, 'Could not open bill: $e', isError: true);
    }
    return;
  }
  if (!context.mounted) return;
  final screen = MediaQuery.sizeOf(context);
  final inset = screen.width <= 600 ? 8.0 : 24.0;
  final dialogWidth =
      (screen.width - inset * 2).clamp(280.0, 1120.0).toDouble();
  final dialogHeight =
      (screen.height - inset * 2).clamp(320.0, 780.0).toDouble();
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => Dialog(
      insetPadding: EdgeInsets.all(inset),
      backgroundColor: AppColors.background,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: NewBillScreen(
          editing: saved,
          onDone: () => Navigator.of(dialogContext).pop(),
        ),
      ),
    ),
  );
}

Future<void> showInvoiceActions(BuildContext context, Invoice invoice) async {
  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.white,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 460),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SoftIconBox(
                  icon: Icons.receipt_long_outlined,
                  size: 40,
                  iconSize: 19,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        invoice.invoiceNo,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${invoice.customerName} · ${formatBillDate(invoice.createdAt)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              formatMoney(invoice.total),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.text,
                letterSpacing: -0.5,
              ),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(sheetContext).pop('view'),
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('View bill'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop('edit'),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit bill'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(sheetContext).pop('print'),
                    icon: const Icon(Icons.print_outlined, size: 18),
                    label: const Text('Print receipt'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted) return;
  if (action == 'view') {
    await previewInvoice(context, invoice);
  } else if (action == 'edit') {
    await editInvoice(context, invoice);
  } else if (action == 'print') {
    await reprintInvoice(context, invoice);
  }
}

/// Bill row used on the dashboard and invoices list.
class InvoiceTile extends StatelessWidget {
  const InvoiceTile({super.key, required this.invoice, this.onTap});

  final Invoice invoice;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap ?? () => showInvoiceActions(context, invoice),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            const SoftIconBox(
              icon: Icons.receipt_long_outlined,
              background: AppColors.primaryLight,
              size: 42,
              iconSize: 20,
              radius: 12,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    invoice.invoiceNo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${invoice.customerName} · ${formatBillDate(invoice.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 104),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  formatMoney(invoice.total),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.muted,
              size: 21,
            ),
          ],
        ),
      ),
    );
  }
}
