import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/models.dart';
import '../utils/formatters.dart';

/// Prints bills on a 2-inch (50.8 mm) wide thermal printer.
///
/// The print dialog lets the user pick the installed thermal printer. The page
/// width is fixed at 2 inch; the height follows the bill so nothing is cut off.
///
/// The bill follows the shop's printed design: medical cross logo and shop
/// header, a bill-no/date box with icons, customer details, a rounded blue item
/// table (S.No, medicine, quantity, M-E-N and amount), a subtotal strip, a
/// highlighted TOTAL bar, the M-E-N legend, terms with info badge and the
/// thank-you footer.
class PrintService {
  static const double paperWidthPt = 144; // 2 inch (50.8 mm)
  static const double _margin = 6.5;

  static const PdfColor _navy = PdfColor.fromInt(0xFF0A2247);
  static const PdfColor _blue = PdfColor.fromInt(0xFF0D56A4);
  static const PdfColor _totalBlue = PdfColor.fromInt(0xFF014991);
  static const PdfColor _lightBlue = PdfColor.fromInt(0xFFE4EEFA);
  static const PdfColor _legendBlue = PdfColor.fromInt(0xFFECF0F9);
  static const PdfColor _paleGray = PdfColor.fromInt(0xFFF0F2F7);
  static const PdfColor _border = PdfColor.fromInt(0xFFCBD5E1);
  static const PdfColor _headerDivider = PdfColor.fromInt(0xFF4781BE);
  static const PdfColor _body = PdfColor.fromInt(0xFF111827);
  static const PdfColor _muted = PdfColor.fromInt(0xFF4B5563);

  static const String _logoSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <rect x="21" y="6" width="22" height="52" rx="3" fill="#0460AD"/>
  <rect x="6" y="21" width="52" height="22" rx="3" fill="#0460AD"/>
  <path d="M 19 52 C 23 36, 37 28, 59 23 C 58 34, 51 40, 39 40 C 31 40, 25 45, 22 52 Z"
        fill="#0A92BC" stroke="#FFFFFF" stroke-width="2.6" stroke-linejoin="round"/>
</svg>
''';

  static const String _docIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E293B" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/>
  <polyline points="14 2 14 8 20 8"/>
  <line x1="8" y1="13" x2="16" y2="13"/>
  <line x1="8" y1="17" x2="14" y2="17"/>
</svg>
''';

  static const String _calendarIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E293B" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">
  <rect x="3" y="4" width="18" height="17" rx="2"/>
  <line x1="16" y1="2" x2="16" y2="6"/>
  <line x1="8" y1="2" x2="8" y2="6"/>
  <line x1="3" y1="9.5" x2="21" y2="9.5"/>
  <line x1="8" y1="14" x2="10" y2="14"/>
  <line x1="14" y1="14" x2="16" y2="14"/>
  <line x1="8" y1="17.5" x2="10" y2="17.5"/>
</svg>
''';

  static const String _personIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E293B" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="8" r="4"/>
  <path d="M4 20c0-4 3.6-6.5 8-6.5s8 2.5 8 6.5z"/>
</svg>
''';

  static const String _phoneIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E293B" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
  <path d="M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72c.13.96.36 1.9.7 2.81a2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45c.91.34 1.85.57 2.81.7A2 2 0 0 1 22 16.92z"/>
</svg>
''';

  static const String _infoIconSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#1E293B" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">
  <circle cx="12" cy="12" r="9.5"/>
  <line x1="12" y1="11" x2="12" y2="16.5"/>
  <circle cx="12" cy="7.8" r="0.8" fill="#1E293B"/>
</svg>
''';

  static const String _swooshSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 120 12" fill="none">
  <path d="M 4 9.5 Q 52 1.5 114 4.5" stroke="#0D56A4" stroke-width="2.2" stroke-linecap="round"/>
</svg>
''';

  static Future<void> printReceipt(
    SavedInvoice saved,
    BillTemplate template,
  ) async {
    await Printing.layoutPdf(
      name: 'Bill ${saved.invoice.invoiceNo}',
      onLayout: (_) async => _buildDocument(saved, template).save(),
    );
  }

  static Future<Uint8List> buildPdf(
    SavedInvoice saved,
    BillTemplate template,
  ) {
    return _buildDocument(saved, template).save();
  }

  /// Morning-evening-night dosage label, for example `1-0-1`.
  static String dosageText(int morning, int evening, int night) {
    if (morning == 0 && evening == 0 && night == 0) return '-';
    return '$morning-$evening-$night';
  }

  /// Separates a combined thank-you message such as `'Thank you! Visit again.'`
  /// into the main script heading and the flanked footer line.
  static ({String headline, String subtitle}) splitThankYou(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return (headline: 'Thank you!', subtitle: 'Visit again.');
    }
    final match =
        RegExp(r'\s*visit\s+again\.?\s*$', caseSensitive: false).firstMatch(
      trimmed,
    );
    if (match != null) {
      final before = trimmed.substring(0, match.start).trim();
      return (
        headline: before.isEmpty ? 'Thank you!' : before,
        subtitle: 'Visit again.',
      );
    }
    return (headline: trimmed, subtitle: 'Visit again.');
  }

  static pw.Document _buildDocument(
    SavedInvoice saved,
    BillTemplate template,
  ) {
    final document = pw.Document();
    final invoice = saved.invoice;
    final dateFormat = DateFormat('dd/MM/yyyy hh:mm a');
    final height = _pageHeight(saved, template);
    final thankParts = splitThankYou(template.thankYou);

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat(paperWidthPt, height, marginAll: _margin),
        build: (context) => [
          _header(template),
          _rule(),
          _infoBox([
            _infoRow(
              _docIconSvg,
              'Bill No',
              invoice.invoiceNo,
            ),
            _infoRow(
              _calendarIconSvg,
              'Date',
              dateFormat.format(invoice.createdAt ?? DateTime.now()),
            ),
          ]),
          if (invoice.customerName.trim().isNotEmpty ||
              invoice.customerPhone.trim().isNotEmpty) ...[
            pw.SizedBox(height: 5),
            ..._customerBlock(invoice),
          ],
          pw.SizedBox(height: 6),
          _itemTable(saved.items),
          pw.SizedBox(height: 5),
          _amountBox(invoice),
          pw.SizedBox(height: 4.5),
          _totalBar(invoice),
          pw.SizedBox(height: 5.5),
          _legendBar(),
          if (template.footerNote.isNotEmpty) ...[
            pw.SizedBox(height: 5),
            _centered(
              template.footerNote,
              style: pw.TextStyle(fontSize: 5.2, color: _muted),
            ),
          ],
          if (template.terms.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            _noteWithLines(template.terms, leadingIconSvg: _infoIconSvg),
          ],
          pw.SizedBox(height: 7),
          _thankYouBlock(thankParts.headline),
          pw.SizedBox(height: 3),
          _noteWithLines(thankParts.subtitle),
        ],
      ),
    );
    return document;
  }

  /// Logo, vertical divider, shop name and address centered as a unit.
  static pw.Widget _header(BillTemplate template) {
    final shopName =
        template.shopName.trim().isEmpty ? 'MEDICAL STORE' : template.shopName;
    final contact = [
      if (template.phone.isNotEmpty) 'Ph: ${template.phone}',
      if (template.gstin.isNotEmpty) 'GSTIN: ${template.gstin}',
    ].join('  |  ');

    const contentWidth = paperWidthPt - _margin * 2;
    return pw.Center(
      child: pw.ConstrainedBox(
        constraints: const pw.BoxConstraints(maxWidth: contentWidth),
        child: pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.SvgImage(svg: _logoSvg, width: 24, height: 24),
            pw.SizedBox(width: 6),
            pw.Container(width: 0.9, height: 26, color: _navy),
            pw.SizedBox(width: 6),
            pw.Flexible(
              fit: pw.FlexFit.loose,
              child: pw.Column(
                mainAxisSize: pw.MainAxisSize.min,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    shopName.toUpperCase(),
                    maxLines: 2,
                    style: pw.TextStyle(
                      fontSize: 10.5,
                      lineSpacing: 0.95,
                      fontWeight: pw.FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                  if (template.address.isNotEmpty) ...[
                    pw.SizedBox(height: 1.5),
                    pw.Text(
                      template.address,
                      style: pw.TextStyle(
                        fontSize: 5.5,
                        color: _navy,
                        lineSpacing: 1.15,
                      ),
                    ),
                  ],
                  if (contact.isNotEmpty) ...[
                    pw.SizedBox(height: 1),
                    pw.Text(
                      contact,
                      style: pw.TextStyle(fontSize: 4.9, color: _muted),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _rule() => pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.symmetric(vertical: 5.5),
        height: 0.8,
        color: _navy,
      );

  static pw.Widget _infoBox(List<pw.Widget> rows) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 5.5),
      decoration: pw.BoxDecoration(
        color: _lightBlue,
        borderRadius: pw.BorderRadius.circular(5.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) pw.SizedBox(height: 3),
            rows[i],
          ],
        ],
      ),
    );
  }

  static pw.Widget _infoRow(String iconSvg, String label, String value) {
    final labelStyle = pw.TextStyle(
      fontSize: 6.1,
      fontWeight: pw.FontWeight.bold,
      color: _body,
    );
    final valueStyle = pw.TextStyle(
      fontSize: 6.1,
      color: _body,
    );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.SvgImage(svg: iconSvg, width: 7.5, height: 7.5),
        pw.SizedBox(width: 4),
        pw.SizedBox(
          width: 24,
          child: pw.Text(label, style: labelStyle),
        ),
        pw.Text(': ', style: labelStyle),
        pw.Expanded(
          child: pw.Text(
            value,
            style: valueStyle,
            maxLines: 2,
          ),
        ),
      ],
    );
  }

  static List<pw.Widget> _customerBlock(Invoice invoice) {
    final rows = <pw.Widget>[];
    if (invoice.customerName.trim().isNotEmpty) {
      rows.add(
        _detailRow(
          _personIconSvg,
          'Customer',
          invoice.customerName,
          boldValue: true,
        ),
      );
    }
    if (invoice.customerPhone.trim().isNotEmpty) {
      rows.add(
        _detailRow(
          _phoneIconSvg,
          'Mobile',
          invoice.customerPhone,
        ),
      );
    }
    return [
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0) pw.SizedBox(height: 2.5),
        rows[i],
      ],
    ];
  }

  static pw.Widget _detailRow(
    String iconSvg,
    String label,
    String value, {
    bool boldValue = false,
  }) {
    final labelStyle = pw.TextStyle(fontSize: 6.1, color: _body);
    final valueStyle = pw.TextStyle(
      fontSize: 6.1,
      fontWeight: boldValue ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: _body,
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 2),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SvgImage(svg: iconSvg, width: 7.5, height: 7.5),
          pw.SizedBox(width: 4),
          pw.SizedBox(
            width: 30,
            child: pw.Text(label, style: labelStyle),
          ),
          pw.Text(': ', style: labelStyle),
          pw.Expanded(
            child: pw.Text(value, style: valueStyle),
          ),
        ],
      ),
    );
  }

  static pw.Widget _itemTable(List<InvoiceLine> items) {
    final headerStyle = pw.TextStyle(
      fontSize: 5.2,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    );
    final nameStyle = pw.TextStyle(
      fontSize: 5.9,
      lineSpacing: 1.1,
      fontWeight: pw.FontWeight.bold,
      color: _body,
    );
    final priceStyle = pw.TextStyle(fontSize: 4.9, color: _muted);
    final cellStyle = pw.TextStyle(fontSize: 5.8, color: _body);

    const colSno = 15.0;
    const colQty = 14.0;
    const colMen = 19.0;
    const colAmt = 30.0;

    pw.Widget headerDivider() =>
        pw.Container(width: 0.45, height: 11, color: _headerDivider);

    final headerBar = pw.Container(
      color: _blue,
      padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(
            width: colSno,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 1.5),
              child: pw.Text(
                'S.No',
                style: headerStyle,
                textAlign: pw.TextAlign.center,
              ),
            ),
          ),
          headerDivider(),
          pw.Expanded(
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 3),
              child: pw.Text('Medicine / Tablet', style: headerStyle),
            ),
          ),
          headerDivider(),
          pw.SizedBox(
            width: colQty,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 1.5),
              child: pw.Text(
                'Qty',
                style: headerStyle,
                textAlign: pw.TextAlign.center,
              ),
            ),
          ),
          headerDivider(),
          pw.SizedBox(
            width: colMen,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 1.5),
              child: pw.Text(
                'M-E-N',
                style: headerStyle,
                textAlign: pw.TextAlign.center,
              ),
            ),
          ),
          headerDivider(),
          pw.SizedBox(
            width: colAmt,
            child: pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 3),
              child: pw.Text(
                'Amount',
                style: headerStyle,
                textAlign: pw.TextAlign.right,
              ),
            ),
          ),
        ],
      ),
    );

    final bodyTable = pw.Table(
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
      columnWidths: const {
        0: pw.FixedColumnWidth(colSno),
        1: pw.FlexColumnWidth(1),
        2: pw.FixedColumnWidth(colQty),
        3: pw.FixedColumnWidth(colMen),
        4: pw.FixedColumnWidth(colAmt),
      },
      border: pw.TableBorder(
        top: pw.BorderSide(color: _border, width: 0.45),
        horizontalInside: pw.BorderSide(color: _border, width: 0.45),
        verticalInside: pw.BorderSide(color: _border, width: 0.45),
      ),
      children: [
        for (var i = 0; i < items.length; i++)
          pw.TableRow(
            children: [
              _cell(
                pw.Text(
                  '${i + 1}',
                  style: cellStyle,
                  textAlign: pw.TextAlign.center,
                ),
              ),
              _cell(
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(items[i].productName, style: nameStyle),
                    pw.SizedBox(height: 1),
                    pw.Text(
                      '@ Rs ${formatMoneyPlain(items[i].price)}',
                      style: priceStyle,
                    ),
                  ],
                ),
              ),
              _cell(
                pw.Text(
                  '${items[i].qty}',
                  style: cellStyle,
                  textAlign: pw.TextAlign.center,
                ),
              ),
              _cell(
                pw.Text(
                  dosageText(
                    items[i].morning,
                    items[i].evening,
                    items[i].night,
                  ),
                  style: cellStyle,
                  textAlign: pw.TextAlign.center,
                ),
              ),
              _cell(
                pw.Text(
                  'Rs ${formatMoneyPlain(items[i].total)}',
                  style: cellStyle,
                  textAlign: pw.TextAlign.right,
                ),
              ),
            ],
          ),
      ],
    );

    if (items.length > 100) {
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [headerBar, bodyTable],
      );
    }

    return pw.Container(
      width: double.infinity,
      decoration: pw.BoxDecoration(
        borderRadius: pw.BorderRadius.circular(5),
        border: pw.Border.all(color: _border, width: 0.6),
      ),
      child: pw.ClipRRect(
        horizontalRadius: 5,
        verticalRadius: 5,
        child: pw.Column(
          mainAxisSize: pw.MainAxisSize.min,
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            headerBar,
            bodyTable,
          ],
        ),
      ),
    );
  }

  static pw.Widget _cell(pw.Widget child) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 3.5, horizontal: 2.5),
        child: child,
      );

  static pw.Widget _amountBox(Invoice invoice) {
    final labelStyle = pw.TextStyle(
      fontSize: 6.4,
      fontWeight: pw.FontWeight.bold,
      color: _body,
    );
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4.5),
      decoration: pw.BoxDecoration(
        color: _paleGray,
        borderRadius: pw.BorderRadius.circular(4.5),
        border: pw.Border.all(color: _border, width: 0.4),
      ),
      child: pw.Column(
        children: [
          _amountRow('Subtotal', invoice.subtotal, labelStyle),
          if (invoice.discount > 0) ...[
            pw.SizedBox(height: 2.5),
            _amountRow('Discount', -invoice.discount, labelStyle),
          ],
        ],
      ),
    );
  }

  static pw.Widget _amountRow(
    String label,
    double amount,
    pw.TextStyle style,
  ) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: style),
        pw.Text('Rs ${formatMoneyPlain(amount)}', style: style),
      ],
    );
  }

  static pw.Widget _totalBar(Invoice invoice) {
    return pw.Container(
      width: double.infinity,
      padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: pw.BoxDecoration(
        color: _totalBlue,
        borderRadius: pw.BorderRadius.circular(5.5),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.Text(
            'TOTAL',
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
          pw.Container(
            constraints: const pw.BoxConstraints(minWidth: 42),
            alignment: pw.Alignment.center,
            padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              borderRadius: pw.BorderRadius.circular(4),
            ),
            child: pw.Text(
              'Rs ${formatMoneyPlain(invoice.total)}',
              style: pw.TextStyle(
                fontSize: 9,
                fontWeight: pw.FontWeight.bold,
                color: _navy,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _legendBar() {
    final label = pw.TextStyle(
      fontSize: 5.5,
      fontWeight: pw.FontWeight.bold,
      color: _navy,
    );
    final rest = pw.TextStyle(fontSize: 5.5, color: _body);
    return pw.Container(
      width: double.infinity,
      alignment: pw.Alignment.center,
      padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: pw.BoxDecoration(
        color: _legendBlue,
        borderRadius: pw.BorderRadius.circular(4.5),
      ),
      child: pw.RichText(
        textAlign: pw.TextAlign.center,
        text: pw.TextSpan(
          children: [
            pw.TextSpan(text: 'M-E-N', style: label),
            pw.TextSpan(text: ' = Morning – Evening – Night', style: rest),
          ],
        ),
      ),
    );
  }

  /// Small centred note flanked by short rules, with an optional leading icon.
  static pw.Widget _noteWithLines(String text, {String? leadingIconSvg}) {
    final line = pw.Container(height: 0.5, color: _border);
    final textWidget = pw.Text(
      text,
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(
        fontSize: 5.5,
        lineSpacing: 1.2,
        color: _muted,
      ),
    );
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Expanded(child: line),
        pw.SizedBox(width: 4),
        if (leadingIconSvg != null) ...[
          pw.SvgImage(svg: leadingIconSvg, width: 6.5, height: 6.5),
          pw.SizedBox(width: 2.5),
        ],
        pw.Flexible(
          flex: 10,
          fit: pw.FlexFit.loose,
          child: textWidget,
        ),
        pw.SizedBox(width: 4),
        pw.Expanded(child: line),
      ],
    );
  }

  static pw.Widget _thankYouBlock(String headline) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Center(
          child: pw.Text(
            headline,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: pw.Font.timesBoldItalic(),
              fontSize: 14.5,
              color: _blue,
            ),
          ),
        ),
        pw.SizedBox(height: 1),
        pw.Center(
          child: pw.SvgImage(svg: _swooshSvg, width: 52, height: 5),
        ),
      ],
    );
  }

  static pw.Widget _centered(
    String text, {
    required pw.TextStyle style,
  }) {
    return pw.Container(
      width: double.infinity,
      alignment: pw.Alignment.center,
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: style,
      ),
    );
  }

  /// Rough content height so the paper follows the bill length. Long bills are
  /// estimated generously; the multi-page fallback keeps anything extra from
  /// being dropped.
  static double _pageHeight(SavedInvoice saved, BillTemplate template) {
    const contentWidth = paperWidthPt - _margin * 2;

    double lines(String text, double fontSize, double width) {
      if (text.isEmpty) return 0;
      final perLine = (width / (fontSize * 0.55)).floor().clamp(4, 999);
      return ((text.length + perLine - 1) ~/ perLine).toDouble();
    }

    var height = 0.0;
    height += 32; // header
    height += 12; // rule + spacing
    height += 33; // bill no / date box
    height += 8; // gap
    if (template.address.isNotEmpty) {
      height += lines(template.address, 5.5, contentWidth - 42) * 6.5;
    }
    if (saved.invoice.customerName.trim().isNotEmpty) height += 10;
    if (saved.invoice.customerPhone.trim().isNotEmpty) height += 10;
    height += 16; // table header
    for (final item in saved.items) {
      final nameLines = lines(item.productName, 5.9, contentWidth - 78);
      height += 10 + (nameLines < 1 ? 1 : nameLines) * 9;
    }
    height += 28; // subtotal box (+ discount)
    height += 28; // total bar
    height += 22; // M-E-N legend
    height += lines(template.footerNote, 5.2, contentWidth) * 7 + 5;
    height += lines(template.terms, 5.5, contentWidth - 36) * 7 + 6;
    height += 46; // thank you + swoosh + visit again
    height += 14; // bottom margin

    final padded = height * 1.12 + 12;
    return padded < 215 ? 215 : padded;
  }
}
