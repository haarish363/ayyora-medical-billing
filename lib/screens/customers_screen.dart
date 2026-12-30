import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/common.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Customer> _filtered(List<Customer> all) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return all;
    return all
        .where((customer) =>
            customer.name.toLowerCase().contains(q) ||
            customer.phone.toLowerCase().contains(q) ||
            customer.address.toLowerCase().contains(q))
        .toList();
  }

  String _templateName(AppState state, int? id) {
    if (id == null) return 'Default layout';
    for (final template in state.templates) {
      if (template.id == id) return template.name;
    }
    return 'Default layout';
  }

  Future<void> _openEditor(BuildContext context, {Customer? customer}) async {
    final state = context.read<AppState>();
    final draft = await showDialog<_CustomerDraft>(
      context: context,
      builder: (_) => _CustomerDialog(
        customer: customer,
        templates: state.templates,
      ),
    );
    if (draft == null) return;
    try {
      if (customer == null) {
        await state.addCustomer(
          name: draft.name,
          phone: draft.phone,
          address: draft.address,
          templateId: draft.templateId,
        );
      } else {
        await state.updateCustomer(
          id: customer.id,
          name: draft.name,
          phone: draft.phone,
          address: draft.address,
          templateId: draft.templateId,
        );
      }
      if (context.mounted) {
        showAppMessage(
          context,
          customer == null ? 'Customer added' : 'Customer updated',
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not save customer: $e', isError: true);
      }
    }
  }

  Future<void> _confirmDelete(BuildContext context, Customer customer) async {
    final state = context.read<AppState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Customer?'),
        content: Text(
          '${customer.name} will be removed. Their old bills are kept.',
        ),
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
      await state.deleteCustomer(customer.id);
      if (context.mounted) {
        showAppMessage(context, 'Customer deleted');
      }
    } catch (e) {
      if (context.mounted) {
        showAppMessage(context, 'Could not delete: $e', isError: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final customers = _filtered(state.customers);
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
                title: 'Customers',
                subtitle:
                    'Save customers and pick their default bill layout for faster billing',
                actions: [
                  FilledButton.icon(
                    onPressed: () => _openEditor(context),
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: const Text('Add Customer'),
                  ),
                ],
              ),
              body: AppCard(
                padding: EdgeInsets.all(compact ? 12 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final countLabel = hasQuery
                            ? '${customers.length} of ${state.customers.length}'
                            : '${state.customers.length} customer${state.customers.length == 1 ? '' : 's'}';
                        final countPill = StatusPill(
                          label: countLabel,
                          icon: Icons.groups_outlined,
                        );
                        final search = AppSearchField(
                          key: const ValueKey('customer-search-field'),
                          controller: _searchController,
                          hintText: 'Search customer by name or phone...',
                          onChanged: (value) => setState(() => _query = value),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                        );
                        if (constraints.maxWidth < 520) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              search,
                              const SizedBox(height: 10),
                              countPill,
                            ],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: search),
                            const SizedBox(width: 12),
                            countPill,
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    if (customers.isEmpty)
                      EmptyHint(
                        icon: state.customers.isEmpty
                            ? Icons.people_alt_outlined
                            : Icons.search_off_rounded,
                        title: state.customers.isEmpty
                            ? 'No customers yet'
                            : 'No customers found',
                        message: state.customers.isEmpty
                            ? 'Add a customer to attach their phone number and default bill layout.'
                            : 'Try a different name, phone number or address.',
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < customers.length; i++) ...[
                            if (i > 0) const Divider(height: 1),
                            _CustomerRow(
                              customer: customers[i],
                              templateName: _templateName(
                                state,
                                customers[i].templateId,
                              ),
                              onEdit: () => _openEditor(
                                context,
                                customer: customers[i],
                              ),
                              onDelete: () =>
                                  _confirmDelete(context, customers[i]),
                            ),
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

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({
    required this.customer,
    required this.templateName,
    required this.onEdit,
    required this.onDelete,
  });

  final Customer customer;
  final String templateName;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  Widget _rowButton({
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 18, color: color),
      style: IconButton.styleFrom(
        minimumSize: const Size(34, 34),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final avatar = Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primaryLight,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials(customer.name),
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      ),
    );

    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          customer.name,
          softWrap: true,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.text,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.phone_outlined,
                size: 12, color: AppColors.secondary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                customer.phone.isEmpty ? 'No phone' : customer.phone,
                softWrap: true,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.secondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );

    final address = customer.address.isEmpty ? '—' : customer.address;
    final pill = StatusPill(
      label: templateName,
      icon: Icons.description_outlined,
    );
    final editButton = _rowButton(
      tooltip: 'Edit customer',
      icon: Icons.edit_outlined,
      color: AppColors.primaryDark,
      onPressed: onEdit,
    );
    final deleteButton = _rowButton(
      tooltip: 'Delete customer',
      icon: Icons.delete_outline_rounded,
      color: const Color(0xFF8A99A3),
      onPressed: onDelete,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                avatar,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      identity,
                      if (customer.address.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icon(Icons.location_on_outlined,
                                  size: 13, color: AppColors.muted),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                address,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.35,
                                  color: AppColors.secondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 8),
                      pill,
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [editButton, deleteButton],
                ),
              ],
            );
          }
          return Row(
            children: [
              avatar,
              const SizedBox(width: 14),
              Expanded(flex: 4, child: identity),
              const SizedBox(width: 12),
              Expanded(
                flex: 4,
                child: Text(
                  address,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: AppColors.secondary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 180),
                child: pill,
              ),
              const SizedBox(width: 6),
              editButton,
              deleteButton,
            ],
          );
        },
      ),
    );
  }
}

class _CustomerDraft {
  const _CustomerDraft({
    required this.name,
    required this.phone,
    required this.address,
    this.templateId,
  });

  final String name;
  final String phone;
  final String address;
  final int? templateId;
}

class _CustomerDialog extends StatefulWidget {
  const _CustomerDialog({this.customer, required this.templates});

  final Customer? customer;
  final List<BillTemplate> templates;

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  int _templateId = 0;

  @override
  void initState() {
    super.initState();
    final customer = widget.customer;
    _name = TextEditingController(text: customer?.name ?? '');
    _phone = TextEditingController(text: customer?.phone ?? '');
    _address = TextEditingController(text: customer?.address ?? '');
    _templateId = customer?.templateId ?? 0;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.customer != null;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Text(editing ? 'Edit Customer' : 'Add Customer'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 4),
                TextFormField(
                  key: const ValueKey('customer-name-field'),
                  controller: _name,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: 'Name *',
                    prefixIcon: Icon(Icons.person_outline, size: 19),
                  ),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Enter the customer name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('customer-phone-field'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Phone',
                    prefixIcon: Icon(Icons.phone_outlined, size: 19),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const ValueKey('customer-address-field'),
                  controller: _address,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Address',
                    prefixIcon: Icon(Icons.location_on_outlined, size: 19),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Default bill layout',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                AppDropdown<int>(
                  key: const ValueKey('customer-layout-field'),
                  value: _templateId,
                  items: [
                    const DropdownMenuItem(
                      value: 0,
                      child: Text('Default layout'),
                    ),
                    for (final template in widget.templates)
                      DropdownMenuItem(
                        value: template.id,
                        child: Text(
                          template.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _templateId = value ?? 0),
                ),
                const SizedBox(height: 8),
                const Text(
                  'The layout is picked automatically when this phone number is typed on a new bill.',
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
                    color: AppColors.secondary,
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
              _CustomerDraft(
                name: _name.text.trim(),
                phone: _phone.text.trim(),
                address: _address.text.trim(),
                templateId: _templateId == 0 ? null : _templateId,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
