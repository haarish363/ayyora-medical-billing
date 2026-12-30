import 'package:intl/intl.dart';

final NumberFormat _money = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
);

final DateFormat _billDate = DateFormat('dd MMM yyyy, hh:mm a');
final DateFormat _shortDate = DateFormat('dd/MM/yyyy');
final DateFormat _mediumDate = DateFormat('dd MMM yyyy');

String formatMoney(num value) => _money.format(value);

String formatMoneyPlain(num value) => value.toStringAsFixed(2);

/// Formats a percentage without trailing zeros: 5 -> `5%`, 5.5 -> `5.5%`.
String formatPercent(num value) {
  final text = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
  return '$text%';
}

String formatBillDate(DateTime? date) =>
    date == null ? '—' : _billDate.format(date);

String formatShortDate(DateTime? date) =>
    date == null ? '—' : _shortDate.format(date);

String formatMediumDate(DateTime? date) =>
    date == null ? '—' : _mediumDate.format(date);

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
  return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
      .toUpperCase();
}
