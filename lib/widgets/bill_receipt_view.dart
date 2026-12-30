import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/models.dart';
import '../services/print_service.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

/// Displays a bill in the shop's printed layout directly inside the app:
/// medical cross logo and shop header, bill-no/date card, customer details,
/// rounded blue item table, subtotal strip, TOTAL bar, M-E-N legend, terms,
/// and thank-you footer.
class BillReceiptView extends StatelessWidget {
  const BillReceiptView({
    super.key,
    required this.saved,
    required this.template,
  });

  final SavedInvoice saved;
  final BillTemplate template;

  static const Color _navy = Color(0xFF0A2247);
  static const Color _blue = Color(0xFF0D56A4);
  static const Color _totalBlue = Color(0xFF014991);
  static const Color _lightBlue = Color(0xFFE4EEFA);
  static const Color _legendBlue = Color(0xFFECF0F9);
  static const Color _paleGray = Color(0xFFF0F2F7);
  static const Color _border = Color(0xFFCBD5E1);
  static const Color _body = Color(0xFF111827);
  static const Color _muted = Color(0xFF4B5563);

  @override
  Widget build(BuildContext context) {
    final invoice = saved.invoice;
    final dateFormat = DateFormat('dd/MM/yyyy hh:mm a');
    final thankParts = PrintService.splitThankYou(template.thankYou);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x140F172A),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(template: template),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 12),
            height: 1.2,
            color: _navy,
          ),
          _InfoCard(
            invoiceNo: invoice.invoiceNo,
            dateText: dateFormat.format(invoice.createdAt ?? DateTime.now()),
          ),
          if (invoice.customerName.trim().isNotEmpty ||
              invoice.customerPhone.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            if (invoice.customerName.trim().isNotEmpty)
              _CustomerRow(
                icon: Icons.person_outline_rounded,
                label: 'Customer',
                value: invoice.customerName,
                boldValue: true,
              ),
            if (invoice.customerName.trim().isNotEmpty &&
                invoice.customerPhone.trim().isNotEmpty)
              const SizedBox(height: 5),
            if (invoice.customerPhone.trim().isNotEmpty)
              _CustomerRow(
                icon: Icons.phone_outlined,
                label: 'Mobile',
                value: invoice.customerPhone,
              ),
          ],
          const SizedBox(height: 14),
          _ItemTable(items: saved.items),
          const SizedBox(height: 10),
          _AmountStrip(invoice: invoice),
          const SizedBox(height: 8),
          _TotalBar(total: invoice.total),
          const SizedBox(height: 12),
          const _LegendBar(),
          if (template.footerNote.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              template.footerNote,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11, color: _muted),
            ),
          ],
          if (template.terms.isNotEmpty) ...[
            const SizedBox(height: 12),
            _FlankedNote(
              text: template.terms,
              leadingIcon: Icons.info_outline_rounded,
            ),
          ],
          const SizedBox(height: 14),
          _ThankYouBlock(headline: thankParts.headline),
          const SizedBox(height: 4),
          _FlankedNote(text: thankParts.subtitle),
        ],
      ),
    );
  }
}

/// Interactive modal preview showing the receipt with Print and optional Edit.
Future<void> showBillPreviewDialog(
  BuildContext context, {
  required SavedInvoice saved,
  required BillTemplate template,
  Future<void> Function()? onPrint,
  VoidCallback? onEdit,
  String? title,
}) async {
  await showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final screen = MediaQuery.sizeOf(dialogContext);
      final compact = screen.width < 500;
      return Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 24,
          vertical: 20,
        ),
        backgroundColor: const Color(0xFFF8FAFC),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: screen.height * 0.9,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    const Icon(
                      Icons.receipt_long_outlined,
                      size: 19,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title ?? 'Bill ${saved.invoice.invoiceNo}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.text,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: BillReceiptView(saved: saved, template: template),
                ),
              ),
              if (onPrint != null || onEdit != null) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Row(
                    children: [
                      if (onEdit != null) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(dialogContext).pop();
                              onEdit();
                            },
                            icon: const Icon(Icons.edit_outlined, size: 17),
                            label: const Text('Edit bill'),
                          ),
                        ),
                        if (onPrint != null) const SizedBox(width: 10),
                      ],
                      if (onPrint != null)
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              Navigator.of(dialogContext).pop();
                              await onPrint();
                            },
                            icon: const Icon(Icons.print_outlined, size: 17),
                            label: const Text('Print receipt'),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.template});

  final BillTemplate template;

  @override
  Widget build(BuildContext context) {
    final shopName =
        template.shopName.trim().isEmpty ? 'MEDICAL STORE' : template.shopName;
    final contact = [
      if (template.phone.isNotEmpty) 'Ph: ${template.phone}',
      if (template.gstin.isNotEmpty) 'GSTIN: ${template.gstin}',
    ].join('  |  ');

    return Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(
            width: 44,
            height: 44,
            child: CustomPaint(painter: _CrossLogoPainter()),
          ),
          const SizedBox(width: 11),
          Container(
            width: 1.4,
            height: 44,
            color: BillReceiptView._navy,
          ),
          const SizedBox(width: 11),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  shopName.toUpperCase(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    height: 1.08,
                    fontWeight: FontWeight.w900,
                    color: BillReceiptView._navy,
                    letterSpacing: 0.2,
                  ),
                ),
                if (template.address.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    template.address,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: BillReceiptView._navy,
                    ),
                  ),
                ],
                if (contact.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    contact,
                    style: const TextStyle(
                      fontSize: 10,
                      color: BillReceiptView._muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CrossLogoPainter extends CustomPainter {
  const _CrossLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 64;
    final sy = size.height / 64;
    canvas.save();
    canvas.scale(sx, sy);

    final bluePaint = Paint()
      ..color = const Color(0xFF0460AD)
      ..style = PaintingStyle.fill;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(21, 6, 22, 52),
        const Radius.circular(3),
      ),
      bluePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(6, 21, 52, 22),
        const Radius.circular(3),
      ),
      bluePaint,
    );

    final wavePath = Path()
      ..moveTo(19, 52)
      ..cubicTo(23, 36, 37, 28, 59, 23)
      ..cubicTo(58, 34, 51, 40, 39, 40)
      ..cubicTo(31, 40, 25, 45, 22, 52)
      ..close();

    canvas.drawPath(
      wavePath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      wavePath,
      Paint()
        ..color = const Color(0xFF0A92BC)
        ..style = PaintingStyle.fill,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.invoiceNo, required this.dateText});

  final String invoiceNo;
  final String dateText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: BillReceiptView._lightBlue,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          _row(Icons.description_outlined, 'Bill No', invoiceNo),
          const SizedBox(height: 6),
          _row(Icons.calendar_today_outlined, 'Date', dateText),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 15, color: BillReceiptView._body),
        const SizedBox(width: 8),
        SizedBox(
          width: 50,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: BillReceiptView._body,
            ),
          ),
        ),
        const Text(
          ': ',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: BillReceiptView._body,
          ),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: BillReceiptView._body,
            ),
          ),
        ),
      ],
    );
  }
}

class _CustomerRow extends StatelessWidget {
  const _CustomerRow({
    required this.icon,
    required this.label,
    required this.value,
    this.boldValue = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool boldValue;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: BillReceiptView._body),
          const SizedBox(width: 8),
          SizedBox(
            width: 62,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                color: BillReceiptView._body,
              ),
            ),
          ),
          const Text(
            ': ',
            style: TextStyle(
              fontSize: 12.5,
              color: BillReceiptView._body,
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: boldValue ? FontWeight.w700 : FontWeight.w500,
                color: BillReceiptView._body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemTable extends StatelessWidget {
  const _ItemTable({required this.items});

  final List<InvoiceLine> items;

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );
    const cellStyle = TextStyle(fontSize: 11.5, color: BillReceiptView._body);
    const nameStyle = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: BillReceiptView._body,
    );
    const priceStyle = TextStyle(fontSize: 10.5, color: BillReceiptView._muted);

    Widget headerDivider() =>
        Container(width: 1, height: 18, color: Colors.white24);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: BillReceiptView._border, width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: BillReceiptView._blue,
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  const SizedBox(
                    width: 36,
                    child: Text(
                      'S.No',
                      style: headerStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  headerDivider(),
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Text('Medicine / Tablet', style: headerStyle),
                    ),
                  ),
                  headerDivider(),
                  const SizedBox(
                    width: 34,
                    child: Text(
                      'Qty',
                      style: headerStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  headerDivider(),
                  const SizedBox(
                    width: 46,
                    child: Text(
                      'M-E-N',
                      style: headerStyle,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  headerDivider(),
                  const SizedBox(
                    width: 68,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 7),
                      child: Text(
                        'Amount',
                        style: headerStyle,
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {
                0: FixedColumnWidth(36),
                1: FlexColumnWidth(1),
                2: FixedColumnWidth(34),
                3: FixedColumnWidth(46),
                4: FixedColumnWidth(68),
              },
              border: const TableBorder(
                top: BorderSide(color: BillReceiptView._border, width: 0.8),
                horizontalInside:
                    BorderSide(color: BillReceiptView._border, width: 0.8),
                verticalInside:
                    BorderSide(color: BillReceiptView._border, width: 0.8),
              ),
              children: [
                for (var i = 0; i < items.length; i++)
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        child: Text(
                          '${i + 1}',
                          style: cellStyle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 7, horizontal: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(items[i].productName, style: nameStyle),
                            const SizedBox(height: 1),
                            Text(
                              '@ Rs ${formatMoneyPlain(items[i].price)}',
                              style: priceStyle,
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        child: Text(
                          '${items[i].qty}',
                          style: cellStyle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 4),
                        child: Text(
                          PrintService.dosageText(
                            items[i].morning,
                            items[i].evening,
                            items[i].night,
                          ),
                          style: cellStyle,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            vertical: 8, horizontal: 7),
                        child: Text(
                          'Rs ${formatMoneyPlain(items[i].total)}',
                          style: cellStyle,
                          textAlign: TextAlign.right,
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AmountStrip extends StatelessWidget {
  const _AmountStrip({required this.invoice});

  final Invoice invoice;

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w700,
      color: BillReceiptView._body,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: BillReceiptView._paleGray,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFDCE3EE)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Subtotal', style: style),
              Text('Rs ${formatMoneyPlain(invoice.subtotal)}', style: style),
            ],
          ),
          if (invoice.discount > 0) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Discount', style: style),
                Text('- Rs ${formatMoneyPlain(invoice.discount)}',
                    style: style),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TotalBar extends StatelessWidget {
  const _TotalBar({required this.total});

  final double total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: BillReceiptView._totalBlue,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'TOTAL',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.4,
            ),
          ),
          Container(
            constraints: const BoxConstraints(minWidth: 96),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'Rs ${formatMoneyPlain(total)}',
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: BillReceiptView._navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendBar extends StatelessWidget {
  const _LegendBar();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: BillReceiptView._legendBlue,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'M-E-N',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: BillReceiptView._navy,
              ),
            ),
            TextSpan(
              text: '  =  Morning – Evening – Night',
              style: TextStyle(
                fontSize: 11.5,
                color: BillReceiptView._body,
              ),
            ),
          ],
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _FlankedNote extends StatelessWidget {
  const _FlankedNote({required this.text, this.leadingIcon});

  final String text;
  final IconData? leadingIcon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(height: 1, color: BillReceiptView._border),
        ),
        const SizedBox(width: 8),
        if (leadingIcon != null) ...[
          Icon(leadingIcon, size: 15, color: BillReceiptView._body),
          const SizedBox(width: 5),
        ],
        Flexible(
          flex: 6,
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11.5,
              height: 1.3,
              color: BillReceiptView._muted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(height: 1, color: BillReceiptView._border),
        ),
      ],
    );
  }
}

class _ThankYouBlock extends StatelessWidget {
  const _ThankYouBlock({required this.headline});

  final String headline;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          headline,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'cursive',
            fontFamilyFallback: ['Segoe Script', 'Georgia', 'serif'],
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w700,
            fontSize: 27,
            height: 1.05,
            color: BillReceiptView._blue,
          ),
        ),
        const SizedBox(height: 2),
        const SizedBox(
          width: 112,
          height: 10,
          child: CustomPaint(painter: _SwooshPainter()),
        ),
      ],
    );
  }
}

class _SwooshPainter extends CustomPainter {
  const _SwooshPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(4, size.height * 0.8)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.1,
        size.width - 4,
        size.height * 0.35,
      );
    canvas.drawPath(
      path,
      Paint()
        ..color = BillReceiptView._blue
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
