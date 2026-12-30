import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/print_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/bill_receipt_view.dart';
import '../widgets/common.dart';

class NewBillScreen extends StatefulWidget {
  const NewBillScreen({super.key, this.editing, this.onDone, this.onBack});

  /// When provided, the screen edits this saved bill instead of creating one.
  final SavedInvoice? editing;

  /// Called after an edit is saved or the editor is cancelled.
  final VoidCallback? onDone;

  /// Called when the user taps the back button.
  final VoidCallback? onBack;

  @override
  State<NewBillScreen> createState() => _NewBillScreenState();
}

class _NewBillScreenState extends State<NewBillScreen> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _discountController =
      TextEditingController(text: '0');
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final List<CartLine> _cart = [];

  /// Quantities already billed by the bill being edited (returned to stock
  /// when the bill is updated), keyed by product id.
  final Map<int, int> _editingQty = {};

  String _query = '';
  int? _templateId;
  bool _saving = false;
  bool _nameAutoFilled = false;

  bool get _isEditing => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) {
      _loadInvoice(editing);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AppState>().refreshProducts().catchError((_) {});
    });
  }

  void _loadInvoice(SavedInvoice saved) {
    final state = context.read<AppState>();
    final invoice = saved.invoice;
    _phoneController.text = invoice.customerPhone;
    _nameController.text =
        invoice.customerName == 'Walk-in customer' ? '' : invoice.customerName;
    _discountController.text =
        invoice.discount == invoice.discount.roundToDouble()
            ? invoice.discount.toStringAsFixed(0)
            : invoice.discount.toStringAsFixed(2);
    _templateId = invoice.templateId;
    _cart.clear();
    _editingQty.clear();
    for (final item in saved.items) {
      if (item.productId == null) continue;
      Product? product;
      for (final candidate in state.products) {
        if (candidate.id == item.productId) {
          product = candidate;
          break;
        }
      }
      if (product == null) continue;
      _editingQty[product.id] = (_editingQty[product.id] ?? 0) + item.qty;
      _cart.add(CartLine(
        product: product,
        qty: item.qty,
        morning: item.morning,
        evening: item.evening,
        night: item.night,
      ));
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _discountController.dispose();
    _phoneController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  double get _subtotal =>
      _cart.fold<double>(0, (sum, line) => sum + line.total);

  double get _discountInput {
    final value = double.tryParse(_discountController.text.trim()) ?? 0;
    return value < 0 ? 0 : value;
  }

  double get _discount =>
      _discountInput > _subtotal ? _subtotal : _discountInput;

  double get _total => _subtotal - _discount;

  /// Stock that can be billed: current stock, plus the quantity already on
  /// this bill when editing (the update puts it back before re-checking).
  int _availableStock(Product product) =>
      product.stock + (_editingQty[product.id] ?? 0);

  void _addProduct(Product product) {
    final available = _availableStock(product);
    if (available <= 0) {
      showAppMessage(context, '${product.name} is out of stock', isError: true);
      return;
    }
    setState(() {
      final index = _cart.indexWhere((line) => line.product.id == product.id);
      if (index >= 0) {
        final line = _cart[index];
        if (line.qty < available) {
          line.qty++;
        } else {
          showAppMessage(
            context,
            'Only $available tablets of ${product.name} in stock',
            isError: true,
          );
        }
      } else {
        _cart.add(CartLine(product: product));
      }
    });
  }

  void _changeQty(CartLine line, int delta) {
    setState(() {
      final next = line.qty + delta;
      final available = _availableStock(line.product);
      if (next < 1) {
        _cart.remove(line);
      } else if (next > available) {
        showAppMessage(
          context,
          'Only $available tablets in stock',
          isError: true,
        );
      } else {
        line.qty = next;
      }
    });
  }

  void _onPhoneChanged(String value) {
    final state = context.read<AppState>();
    final match = state.customerByPhone(value);
    setState(() {
      if (match != null) {
        _nameController.text = match.name;
        _nameAutoFilled = true;
        if (match.templateId != null) _templateId = match.templateId;
      } else if (_nameAutoFilled) {
        _nameController.clear();
        _nameAutoFilled = false;
      }
    });
  }

  /// Saves the customer once: finds by phone, creates it if new, or renames
  /// the existing customer when the name was changed.
  Future<Customer?> _resolveCustomer(
    AppState state, {
    required String rawName,
    required String phone,
    int? templateId,
  }) async {
    if (phone.isEmpty) return null;
    final existing = state.customerByPhone(phone);
    if (existing == null) {
      if (rawName.isEmpty) return null;
      return state.addCustomer(
        name: rawName,
        phone: phone,
        address: '',
        templateId: templateId,
      );
    }
    if (rawName.isNotEmpty && rawName != existing.name) {
      await state.updateCustomer(
        id: existing.id,
        name: rawName,
        phone: existing.phone,
        address: existing.address,
        templateId: existing.templateId,
      );
      return Customer(
        id: existing.id,
        name: rawName,
        phone: existing.phone,
        address: existing.address,
        templateId: existing.templateId,
        createdAt: existing.createdAt,
      );
    }
    return existing;
  }

  void _previewDraft(AppState state, int? templateId) {
    if (_cart.isEmpty) return;
    final phone = _phoneController.text.trim();
    final rawName = _nameController.text.trim();
    final customerName = rawName.isEmpty ? 'Walk-in customer' : rawName;
    final editing = widget.editing?.invoice;
    final draft = SavedInvoice(
      invoice: Invoice(
        id: editing?.id ?? 0,
        invoiceNo: editing?.invoiceNo ?? 'PREVIEW',
        customerName: customerName,
        customerPhone: phone,
        subtotal: _subtotal,
        discount: _discount,
        total: _total,
        templateId: templateId,
        createdAt: editing?.createdAt ?? DateTime.now(),
      ),
      items: [
        for (final line in _cart)
          InvoiceLine(
            productId: line.product.id,
            productName: line.product.name,
            qty: line.qty,
            price: line.price,
            total: line.total,
            morning: line.morning,
            evening: line.evening,
            night: line.night,
          ),
      ],
    );
    showBillPreviewDialog(
      context,
      saved: draft,
      template: state.templateById(templateId),
      title: _isEditing
          ? 'Bill Preview · ${draft.invoice.invoiceNo}'
          : 'Bill Preview',
    );
  }

  Future<void> _save({required bool print, int? templateId}) async {
    final state = context.read<AppState>();
    if (_cart.isEmpty) {
      showAppMessage(context, 'Add at least one tablet to the bill',
          isError: true);
      return;
    }
    final short =
        _cart.where((line) => line.qty > _availableStock(line.product));
    if (short.isNotEmpty) {
      showAppMessage(
        context,
        'Not enough stock for ${short.first.product.name}',
        isError: true,
      );
      return;
    }

    final phone = _phoneController.text.trim();
    final rawName = _nameController.text.trim();
    setState(() => _saving = true);
    try {
      final customer = await _resolveCustomer(
        state,
        rawName: rawName,
        phone: phone,
        templateId: templateId,
      );
      final customerName =
          customer?.name ?? (rawName.isEmpty ? 'Walk-in customer' : rawName);

      final SavedInvoice saved;
      if (_isEditing) {
        saved = await state.updateInvoice(
          invoiceId: widget.editing!.invoice.id,
          customer: customer,
          customerName: customerName,
          customerPhone: phone,
          lines: List<CartLine>.from(_cart),
          discount: _discount,
          templateId: templateId,
        );
      } else {
        saved = await state.createInvoice(
          customer: customer,
          customerName: customerName,
          customerPhone: phone,
          lines: List<CartLine>.from(_cart),
          discount: _discount,
          templateId: templateId,
        );
      }

      if (!mounted) return;
      if (_isEditing) {
        setState(() => _saving = false);
        showAppMessage(
          context,
          'Bill ${saved.invoice.invoiceNo} updated. Stock adjusted.',
        );
        if (print) {
          await PrintService.printReceipt(
            saved,
            state.templateById(saved.invoice.templateId),
          );
        }
        widget.onDone?.call();
        return;
      }

      setState(() {
        _cart.clear();
        _discountController.text = '0';
        _phoneController.clear();
        _nameController.clear();
        _nameAutoFilled = false;
        _query = '';
        _searchController.clear();
        _saving = false;
      });
      showAppMessage(
        context,
        'Bill ${saved.invoice.invoiceNo} saved. Stock updated.',
      );

      if (print) {
        await PrintService.printReceipt(
          saved,
          state.templateById(saved.invoice.templateId),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppMessage(context, 'Could not save the bill: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final templates = state.templates;
    final effectiveTemplateId =
        _templateId ?? (templates.isEmpty ? null : templates.first.id);
    final busy = _saving || state.busy;

    final query = _query.trim().toLowerCase();
    final matches = query.isEmpty
        ? const <Product>[]
        : state.products
            .where((product) =>
                product.name.toLowerCase().contains(query) ||
                (product.code.isNotEmpty &&
                    product.code.toLowerCase().contains(query)))
            .take(8)
            .toList();

    final editingInvoice = widget.editing?.invoice;

    return LayoutBuilder(
      builder: (context, pageConstraints) {
        final compact = pageConstraints.maxWidth <= 768;
        return FixedHeaderPage(
          compact: compact,
          header: PageHeader(
            leading: AppNavButton(onBack: widget.onBack),
            title: _isEditing
                ? 'Edit Bill ${editingInvoice!.invoiceNo}'
                : 'New Bill',
            subtitle: _isEditing
                ? 'Change tablets, quantity, dosage or customer and update the bill'
                : null,
            actions: [
              if (_isEditing)
                OutlinedButton.icon(
                  onPressed: busy ? null : widget.onDone,
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Close'),
                ),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 980;
              final left = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _customerCard(state),
                  const SizedBox(height: 16),
                  _searchCard(matches),
                  const SizedBox(height: 16),
                  _cartCard(),
                ],
              );
              final right = _summaryCard(
                templates: templates,
                effectiveTemplateId: effectiveTemplateId,
                busy: busy,
              );
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: left),
                    const SizedBox(width: 20),
                    SizedBox(width: 330, child: right),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  left,
                  const SizedBox(height: 16),
                  right,
                ],
              );
            },
          ),
        );
      },
    );
  }

  Widget _customerCard(AppState state) {
    final phone = _phoneController.text.trim();
    final matched = state.customerByPhone(phone);

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionTitle('Customer'),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final phoneField = TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                ],
                onChanged: _onPhoneChanged,
                decoration: const InputDecoration(
                  labelText: 'Mobile number',
                  prefixIcon: Icon(Icons.phone_outlined, size: 18),
                  isDense: true,
                ),
              );
              final nameField = TextField(
                controller: _nameController,
                onChanged: (_) => _nameAutoFilled = false,
                decoration: const InputDecoration(
                  labelText: 'Customer name',
                  prefixIcon: Icon(Icons.person_outline, size: 18),
                  isDense: true,
                ),
              );
              if (constraints.maxWidth < 440) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    phoneField,
                    const SizedBox(height: 10),
                    nameField,
                  ],
                );
              }
              return Row(
                children: [
                  SizedBox(width: 220, child: phoneField),
                  const SizedBox(width: 12),
                  Expanded(child: nameField),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  matched != null
                      ? Icons.check_circle_outline
                      : phone.isEmpty
                          ? Icons.info_outline
                          : Icons.person_add_alt_1_outlined,
                  size: 15,
                  color: matched != null
                      ? AppColors.accentDark
                      : const Color(0xFF94A3B8),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  matched != null
                      ? 'Saved customer — ${matched.name} (${matched.phone})'
                      : phone.isEmpty
                          ? 'Type a saved customer number and the name fills in automatically. Leave empty for a walk-in bill.'
                          : 'New number — the name will be saved with this number when you bill.',
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: matched != null
                        ? AppColors.accentDark
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _searchCard(List<Product> matches) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Add tablets'),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search tablet name or code...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
          if (_query.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            if (matches.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                child: Text(
                  'No tablet found. Add it from the Inward screen first.',
                  style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
                ),
              )
            else
              for (final product in matches)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _addProduct(product),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF1E293B),
                                ),
                              ),
                              Text(
                                [
                                  if (product.code.isNotEmpty)
                                    'Code ${product.code}',
                                  if (product.batch.isNotEmpty)
                                    'Batch ${product.batch}',
                                  'Stock ${product.stock}',
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: product.stock > 0
                                      ? const Color(0xFF64748B)
                                      : AppColors.danger,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatMoney(product.price),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Icon(Icons.add_circle,
                            size: 20, color: AppColors.accent),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }

  Widget _cartCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Bill items',
            trailing: StatusPill(
              label: '${_cart.length} item${_cart.length == 1 ? '' : 's'}',
            ),
          ),
          const SizedBox(height: 4),
          if (_cart.isEmpty)
            const EmptyHint(
              icon: Icons.shopping_cart_outlined,
              title: 'No tablets added',
              message:
                  'Search a tablet by name or code above and tap it to add.',
            )
          else
            for (var i = 0; i < _cart.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _cartRow(_cart[i]),
            ],
        ],
      ),
    );
  }

  Widget _cartRow(CartLine line) {
    final available = _availableStock(line.product);
    final overStock = line.qty > available;

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          line.product.name,
          softWrap: true,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1E293B),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            if (line.product.code.isNotEmpty) 'Code ${line.product.code}',
            '${formatMoney(line.price)} each',
            'Stock $available',
          ].join(' · '),
          softWrap: true,
          style: TextStyle(
            fontSize: 11,
            height: 1.35,
            color: overStock ? AppColors.danger : const Color(0xFF64748B),
          ),
        ),
      ],
    );

    final amount = Text(
      formatMoney(line.total),
      textAlign: TextAlign.right,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: Color(0xFF0F172A),
      ),
    );

    final stepper = _QtyStepper(
      qty: line.qty,
      onMinus: () => _changeQty(line, -1),
      onPlus: () => _changeQty(line, 1),
    );

    final removeButton = IconButton(
      tooltip: 'Remove',
      onPressed: () => setState(() => _cart.remove(line)),
      icon:
          const Icon(Icons.delete_outline, size: 18, color: Color(0xFF94A3B8)),
      style: IconButton.styleFrom(
        minimumSize: const Size(36, 36),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 480) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: title),
                    removeButton,
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    stepper,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: amount,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _doseRow(line),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: title),
                  const SizedBox(width: 8),
                  stepper,
                  const SizedBox(width: 14),
                  SizedBox(
                    width: 88,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: amount,
                    ),
                  ),
                  removeButton,
                ],
              ),
              const SizedBox(height: 6),
              _doseRow(line),
            ],
          );
        },
      ),
    );
  }

  Widget _doseRow(CartLine line) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        const Text(
          'Dose  M  E  N',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF64748B),
          ),
        ),
        _DoseField(
          key: ValueKey('m-${line.product.id}'),
          label: 'M',
          initial: line.morning,
          onChanged: (value) => setState(() => line.morning = value),
        ),
        _DoseField(
          key: ValueKey('e-${line.product.id}'),
          label: 'E',
          initial: line.evening,
          onChanged: (value) => setState(() => line.evening = value),
        ),
        _DoseField(
          key: ValueKey('n-${line.product.id}'),
          label: 'N',
          initial: line.night,
          onChanged: (value) => setState(() => line.night = value),
        ),
        Text(
          PrintService.dosageText(
            line.morning,
            line.evening,
            line.night,
          ),
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppColors.accentDark,
          ),
        ),
      ],
    );
  }

  Widget _summaryCard({
    required List<BillTemplate> templates,
    required int? effectiveTemplateId,
    required bool busy,
  }) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Bill summary'),
          const SizedBox(height: 14),
          _amountRow('Subtotal', formatMoney(_subtotal)),
          const SizedBox(height: 14),
          TextField(
            controller: _discountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Discount',
              prefixText: '₹ ',
              isDense: true,
            ),
          ),
          const SizedBox(height: 14),
          _amountRow('Discount', '- ${formatMoney(_discount)}'),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              const Expanded(
                flex: 2,
                child: Text(
                  'Total',
                  softWrap: true,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      formatMoney(_total),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.accentDark,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Text(
            'Bill layout',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 6),
          AppDropdown<int?>(
            value: effectiveTemplateId,
            hint: 'No template',
            items: [
              for (final template in templates)
                DropdownMenuItem(
                  value: template.id,
                  child: Text(
                    template.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (value) => setState(() => _templateId = value),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: busy || _cart.isEmpty
                ? null
                : () => _save(print: true, templateId: effectiveTemplateId),
            icon: const Icon(Icons.print_outlined, size: 18),
            label: Text(
              busy
                  ? 'Saving...'
                  : _isEditing
                      ? 'Update & Print'
                      : 'Save & Print',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy || _cart.isEmpty
                ? null
                : () => _save(print: false, templateId: effectiveTemplateId),
            icon: const Icon(Icons.check_outlined, size: 18),
            label: Text(_isEditing ? 'Update bill only' : 'Save bill only'),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _cart.isEmpty
                ? null
                : () => _previewDraft(
                      context.read<AppState>(),
                      effectiveTemplateId,
                    ),
            icon: const Icon(Icons.visibility_outlined, size: 17),
            label: const Text('Preview bill'),
          ),
          const SizedBox(height: 10),
          const Text(
            'Prints on a 2-inch (50.8 mm) thermal printer with shop name, address, '
            'S.No, dosage (M-E-N) and total. Pick your printer in the print '
            'dialog, or set it as the default printer.',
            style: TextStyle(fontSize: 10.5, color: Color(0xFF94A3B8)),
          ),
        ],
      ),
    );
  }

  Widget _amountRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            softWrap: true,
            style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
          ),
        ),
        const SizedBox(width: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    );
  }
}

class _DoseField extends StatelessWidget {
  const _DoseField({
    super.key,
    required this.label,
    required this.initial,
    required this.onChanged,
  });

  final String label;
  final int initial;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 42,
      child: TextFormField(
        initialValue: initial == 0 ? '' : '$initial',
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(2),
        ],
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          labelStyle: const TextStyle(fontSize: 11),
        ),
        onChanged: (value) {
          final parsed = int.tryParse(value.trim()) ?? 0;
          onChanged(parsed > 99 ? 99 : parsed);
        },
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({
    required this.qty,
    required this.onMinus,
    required this.onPlus,
  });

  final int qty;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _button(Icons.remove, onMinus),
          SizedBox(
            width: 30,
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _button(Icons.add, onPlus),
        ],
      ),
    );
  }

  Widget _button(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(icon, size: 15, color: const Color(0xFF475569)),
      ),
    );
  }
}
