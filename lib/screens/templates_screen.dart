import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/print_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/bill_receipt_view.dart';
import '../widgets/common.dart';

class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  void _openPreview(BuildContext context, BillTemplate template) {
    final sample = SavedInvoice(
      invoice: Invoice(
        id: 0,
        invoiceNo: 'INV-2026-0010',
        customerName: 'Harish',
        customerPhone: '7603972083',
        subtotal: 7.15,
        discount: 0,
        total: 7.15,
        templateId: template.id,
        createdAt: DateTime.now(),
      ),
      items: const [
        InvoiceLine(
          productName: 'Amlodipine 5mg',
          qty: 1,
          price: 1.01,
          total: 1.01,
        ),
        InvoiceLine(
          productName: 'Amoxicillin 500mg',
          qty: 1,
          price: 6.14,
          total: 6.14,
        ),
      ],
    );
    showBillPreviewDialog(
      context,
      saved: sample,
      template: template,
      title: 'Preview · ${template.name}',
      onPrint: () => PrintService.printReceipt(sample, template),
    );
  }

  Future<void> _openEditor(BuildContext context,
      {BillTemplate? template}) async {
    final state = context.read<AppState>();
    final draft = await showDialog<_TemplateDraft>(
      context: context,
      builder: (_) => _TemplateDialog(template: template),
    );
    if (draft == null) return;
    try {
      await state.saveTemplate(
        id: template?.id,
        name: draft.name,
        shopName: draft.shopName,
        address: draft.address,
        phone: draft.phone,
        gstin: draft.gstin,
        footerNote: draft.footerNote,
        terms: draft.terms,
        thankYou: draft.thankYou,
      );
      if (context.mounted) {
        showAppMessage(
          context,
          template == null ? 'Bill layout created' : 'Bill layout updated',
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not save layout: $e', isError: true);
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    AppState state,
    BillTemplate template,
  ) async {
    if (state.templates.length == 1) {
      showAppMessage(
        context,
        'Keep at least one bill layout. Edit this one instead.',
        isError: true,
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Bill Layout?'),
        content: Text('${template.name} will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await state.deleteTemplate(template.id);
      if (context.mounted) {
        showAppMessage(context, 'Bill layout deleted');
      }
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not delete layout: $e', isError: true);
      }
    }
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
            return FixedHeaderPage(
              compact: compact,
              header: PageHeader(
                leading: AppNavButton(onBack: onBack),
                title: 'Customised Bill',
                subtitle:
                    'Create bill layouts with your own shop name, header, terms and footer',
                actions: [
                  FilledButton.icon(
                    onPressed: () => _openEditor(context),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: const Text('New Layout'),
                  ),
                ],
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.templates.isEmpty)
                    const AppCard(
                      child: EmptyHint(
                        icon: Icons.design_services_outlined,
                        title: 'No bill layouts yet',
                        message:
                            'Create a layout to control what is printed on the thermal receipt.',
                      ),
                    )
                  else
                    ResponsiveGrid(
                      minItemWidth: 290,
                      maxColumns: 3,
                      spacing: 16,
                      children: [
                        for (final template in state.templates)
                          _TemplateCard(
                            template: template,
                            customerCount: state.customers
                                .where((customer) =>
                                    customer.templateId == template.id)
                                .length,
                            onEdit: () =>
                                _openEditor(context, template: template),
                            onPreview: () => _openPreview(context, template),
                            onDelete: () =>
                                _confirmDelete(context, state, template),
                          ),
                      ],
                    ),
                  const SizedBox(height: 18),
                  const AppCard(
                    color: Color(0xFFF0FDFA),
                    borderColor: Color(0xFFCCFBF1),
                    padding: EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded,
                            size: 18, color: AppColors.primaryDark),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'The selected layout is used for the thermal receipt. Assign a default layout to a customer, or choose the layout while billing.',
                            softWrap: true,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.customerCount,
    required this.onEdit,
    required this.onPreview,
    required this.onDelete,
  });

  final BillTemplate template;
  final int customerCount;
  final VoidCallback onEdit;
  final VoidCallback onPreview;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
            decoration: const BoxDecoration(
              color: Color(0xFFF3FAF9),
              borderRadius: BorderRadius.vertical(top: Radius.circular(17)),
            ),
            child: Row(
              children: [
                const SoftIconBox(
                  icon: Icons.receipt_long_outlined,
                  size: 36,
                  iconSize: 18,
                  radius: 11,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    template.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                      height: 1.25,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  label:
                      '$customerCount customer${customerCount == 1 ? '' : 's'}',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  template.shopName.isEmpty
                      ? 'No shop name'
                      : template.shopName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  [
                    template.address,
                    template.phone.isEmpty ? '' : 'Ph: ${template.phone}',
                    template.gstin.isEmpty ? '' : 'GSTIN ${template.gstin}',
                  ].where((part) => part.isNotEmpty).join(' · '),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: AppColors.secondary,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        template.terms.isEmpty
                            ? 'No terms added'
                            : template.terms,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.4,
                          color: Color(0xFF475569),
                        ),
                      ),
                      if (template.thankYou.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          template.thankYou,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 2,
                        runSpacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: onEdit,
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: onPreview,
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 36),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            icon:
                                const Icon(Icons.visibility_outlined, size: 16),
                            label: const Text('Preview'),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete layout',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded,
                          size: 19, color: AppColors.muted),
                      style: IconButton.styleFrom(
                        minimumSize: const Size(36, 36),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TemplateDraft {
  const _TemplateDraft({
    required this.name,
    required this.shopName,
    required this.address,
    required this.phone,
    required this.gstin,
    required this.footerNote,
    required this.terms,
    required this.thankYou,
  });

  final String name;
  final String shopName;
  final String address;
  final String phone;
  final String gstin;
  final String footerNote;
  final String terms;
  final String thankYou;
}

class _TemplateDialog extends StatefulWidget {
  const _TemplateDialog({this.template});

  final BillTemplate? template;

  @override
  State<_TemplateDialog> createState() => _TemplateDialogState();
}

class _TemplateDialogState extends State<_TemplateDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _shopName;
  late final TextEditingController _address;
  late final TextEditingController _phone;
  late final TextEditingController _gstin;
  late final TextEditingController _footer;
  late final TextEditingController _terms;
  late final TextEditingController _thankYou;

  @override
  void initState() {
    super.initState();
    final template = widget.template;
    _name = TextEditingController(text: template?.name ?? '');
    _shopName = TextEditingController(text: template?.shopName ?? '');
    _address = TextEditingController(text: template?.address ?? '');
    _phone = TextEditingController(text: template?.phone ?? '');
    _gstin = TextEditingController(text: template?.gstin ?? '');
    _footer = TextEditingController(text: template?.footerNote ?? '');
    _terms = TextEditingController(text: template?.terms ?? '');
    _thankYou = TextEditingController(text: template?.thankYou ?? '');
  }

  @override
  void dispose() {
    for (final controller in [
      _name,
      _shopName,
      _address,
      _phone,
      _gstin,
      _footer,
      _terms,
      _thankYou,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(
        widget.template == null ? 'New Bill Layout' : 'Edit Bill Layout',
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                TextFormField(
                  key: const ValueKey('template-name-field'),
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Layout name *',
                    hintText: 'Example: Clinic bill',
                    prefixIcon: Icon(Icons.style_outlined, size: 19),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Enter a layout name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('template-shop-field'),
                  controller: _shopName,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Shop / clinic name',
                    hintText: 'Printed at the top of the bill',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('template-address-field'),
                  controller: _address,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Address',
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final phoneField = TextFormField(
                      key: const ValueKey('template-phone-field'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Phone'),
                    );
                    final gstinField = TextFormField(
                      key: const ValueKey('template-gstin-field'),
                      controller: _gstin,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(labelText: 'GSTIN'),
                    );
                    if (constraints.maxWidth < 360) {
                      return Column(
                        children: [
                          phoneField,
                          const SizedBox(height: 12),
                          gstinField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: phoneField),
                        const SizedBox(width: 12),
                        Expanded(child: gstinField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('template-footer-field'),
                  controller: _footer,
                  decoration: const InputDecoration(
                    labelText: 'Footer note',
                    hintText: 'Example: Store open 9 AM - 9 PM',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('template-thankyou-field'),
                  controller: _thankYou,
                  decoration: const InputDecoration(
                    labelText: 'Thank you message',
                    hintText: 'Example: Get well soon',
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('template-terms-field'),
                  controller: _terms,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Terms & conditions',
                    alignLabelWithHint: true,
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
          onPressed: () {
            if (_formKey.currentState?.validate() != true) return;
            Navigator.pop(
              context,
              _TemplateDraft(
                name: _name.text.trim(),
                shopName: _shopName.text.trim(),
                address: _address.text.trim(),
                phone: _phone.text.trim(),
                gstin: _gstin.text.trim(),
                footerNote: _footer.text.trim(),
                terms: _terms.text.trim(),
                thankYou: _thankYou.text.trim(),
              ),
            );
          },
          child: const Text('Save Layout'),
        ),
      ],
    );
  }
}
