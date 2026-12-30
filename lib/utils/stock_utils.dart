import 'package:intl/intl.dart';

import '../models/models.dart';

const int lowStockThreshold = 10;
const int nearExpiryDays = 90;

bool isLowStock(Product product) => product.stock <= lowStockThreshold;

/// Reads expiry values saved as `YYYY-MM-DD` or `YYYY-MM`. A month-only value
/// is treated as the last day of that month so near-expiry checks stay safe.
DateTime? parseExpiryDate(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return null;
  final match = RegExp(r'^(\d{4})-(\d{1,2})(?:-(\d{1,2}))?').firstMatch(text);
  if (match == null) return DateTime.tryParse(text);
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  if (year == null || month == null || month < 1 || month > 12) return null;
  final dayRaw = match.group(3);
  if (dayRaw == null) return DateTime(year, month + 1, 0);
  final day = int.tryParse(dayRaw);
  if (day == null || day < 1 || day > 31) return null;
  final candidate = DateTime(year, month, day);
  if (candidate.month != month) return null;
  return candidate;
}

bool isNearExpiry(Product product, {DateTime? now}) {
  final date = parseExpiryDate(product.expiry);
  if (date == null) return false;
  final reference = now ?? DateTime.now();
  final today = DateTime(reference.year, reference.month, reference.day);
  final cutoff = today.add(const Duration(days: nearExpiryDays));
  return !date.isAfter(cutoff);
}

String formatExpiryDisplay(String? raw) {
  final text = raw?.trim() ?? '';
  if (text.isEmpty) return '—';
  final match = RegExp(r'^(\d{4})-(\d{1,2})(?:-(\d{1,2}))?').firstMatch(text);
  if (match == null) return text;
  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  if (year == null || month == null || month < 1 || month > 12) return text;
  if (match.group(3) == null) {
    return DateFormat('MMM yyyy').format(DateTime(year, month));
  }
  final day = int.tryParse(match.group(3)!) ?? 1;
  final parsed = DateTime(year, month, day);
  return DateFormat('dd MMM yyyy').format(parsed);
}
