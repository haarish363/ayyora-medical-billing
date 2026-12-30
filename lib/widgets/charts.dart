import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/categories.dart';
import '../utils/formatters.dart';

class ChartPoint {
  const ChartPoint({required this.label, required this.value});

  final String label;
  final double value;
}

enum SalesRange {
  sevenDays('7 Days'),
  thirtyDays('30 Days'),
  threeMonths('3 Months');

  const SalesRange(this.label);

  final String label;
}

/// Groups recent invoices into daily / 3-day / weekly buckets ending today.
List<ChartPoint> buildSalesPoints(
  List<Invoice> invoices,
  SalesRange range, {
  DateTime? now,
}) {
  final todayRaw = now ?? DateTime.now();
  final today = DateTime(todayRaw.year, todayRaw.month, todayRaw.day);
  late final int bucketDays;
  late final int count;
  switch (range) {
    case SalesRange.sevenDays:
      bucketDays = 1;
      count = 7;
    case SalesRange.thirtyDays:
      bucketDays = 3;
      count = 10;
    case SalesRange.threeMonths:
      bucketDays = 7;
      count = 13;
  }
  final totalDays = bucketDays * count;
  final values = List<double>.filled(count, 0);
  for (final invoice in invoices) {
    final created = invoice.createdAt;
    if (created == null) continue;
    final date = DateTime(created.year, created.month, created.day);
    final daysAgo = today.difference(date).inDays;
    if (daysAgo < 0 || daysAgo >= totalDays) continue;
    final index =
        ((totalDays - 1 - daysAgo) ~/ bucketDays).clamp(0, count - 1);
    values[index] += invoice.total;
  }
  final labelFormat = DateFormat('dd MMM');
  return [
    for (var i = 0; i < count; i++)
      ChartPoint(
        label: labelFormat.format(
          today.subtract(Duration(days: totalDays - 1 - i * bucketDays)),
        ),
        value: values[i],
      ),
  ];
}

class CategorySlice {
  const CategorySlice({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final double value;
  final Color color;
}

class CategoryBreakdown {
  const CategoryBreakdown({
    required this.slices,
    required this.total,
    required this.isSales,
    required this.isCountFallback,
  });

  final List<CategorySlice> slices;
  final double total;
  final bool isSales;
  final bool isCountFallback;

  bool get isEmpty => slices.isEmpty;
}

/// Uses real invoice category sales when available, otherwise falls back to
/// the value of the stock on hand so the dashboard chart is never blank.
CategoryBreakdown buildCategoryBreakdown({
  required List<CategorySale> sales,
  required List<Product> products,
}) {
  final salesMap = <String, double>{};
  for (final sale in sales) {
    final label = sale.category.trim().isEmpty ? 'Others' : sale.category;
    salesMap[label] = (salesMap[label] ?? 0) + sale.total;
  }
  final salesTotal = salesMap.values.fold<double>(0, (a, b) => a + b);
  if (salesTotal > 0) {
    final entries = salesMap.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return CategoryBreakdown(
      slices: [
        for (final entry in entries)
          CategorySlice(
            label: entry.key,
            value: entry.value,
            color: categoryColor(entry.key),
          ),
      ],
      total: salesTotal,
      isSales: true,
      isCountFallback: false,
    );
  }

  final valueMap = <String, double>{};
  for (final product in products) {
    if (product.stock <= 0 || product.price <= 0) continue;
    final category = categoryForProduct(product.name);
    valueMap[category] =
        (valueMap[category] ?? 0) + product.stock * product.price;
  }
  final valueTotal = valueMap.values.fold<double>(0, (a, b) => a + b);
  if (valueTotal > 0) {
    final entries = valueMap.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return CategoryBreakdown(
      slices: [
        for (final entry in entries)
          CategorySlice(
            label: entry.key,
            value: entry.value,
            color: categoryColor(entry.key),
          ),
      ],
      total: valueTotal,
      isSales: false,
      isCountFallback: false,
    );
  }

  final countMap = <String, int>{};
  for (final product in products) {
    final category = categoryForProduct(product.name);
    countMap[category] = (countMap[category] ?? 0) + 1;
  }
  final entries = countMap.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return CategoryBreakdown(
    slices: [
      for (final entry in entries)
        CategorySlice(
          label: entry.key,
          value: entry.value.toDouble(),
          color: categoryColor(entry.key),
        ),
    ],
    total: products.length.toDouble(),
    isSales: false,
    isCountFallback: true,
  );
}

// ------------------------------------------------------------------- helpers

double _niceMax(double maxValue) {
  if (maxValue <= 0) return 1000;
  final rawStep = maxValue / 4;
  final magnitude =
      math.pow(10, (math.log(rawStep) / math.ln10).floor()).toDouble();
  final residual = rawStep / magnitude;
  double niceResidual;
  if (residual <= 1) {
    niceResidual = 1;
  } else if (residual <= 2) {
    niceResidual = 2;
  } else if (residual <= 5) {
    niceResidual = 5;
  } else {
    niceResidual = 10;
  }
  return niceResidual * magnitude * 4;
}

String _trimNumber(double value) {
  final fixed = value.toStringAsFixed(1);
  return fixed.endsWith('.0') ? fixed.substring(0, fixed.length - 2) : fixed;
}

String _axisLabel(double value) {
  if (value == 0) return '0';
  if (value >= 10000000) return '${_trimNumber(value / 10000000)}Cr';
  if (value >= 100000) return '${_trimNumber(value / 100000)}L';
  if (value >= 1000) return '${_trimNumber(value / 1000)}K';
  return value.round().toString();
}

const double _leftPad = 42;
const double _rightPad = 6;
const double _topPad = 12;
const double _bottomPad = 24;

Rect _plotRect(Size size) => Rect.fromLTRB(
      _leftPad,
      _topPad,
      size.width - _rightPad,
      size.height - _bottomPad,
    );

void _drawAxes(
  Canvas canvas,
  Size size,
  Rect plot,
  double maxValue,
) {
  for (var i = 0; i <= 4; i++) {
    final fraction = i / 4;
    final y = plot.bottom - plot.height * fraction;
    final paint = Paint()
      ..color = i == 0
          ? const Color(0xFFDCE9EA)
          : const Color(0xFFEDF4F5)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), paint);

    final label = _axisLabel(maxValue * fraction);
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: AppColors.secondary,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    tp.paint(
      canvas,
      Offset(plot.left - 8 - tp.width, y - tp.height / 2),
    );
  }
}

void _drawXLabels(
  Canvas canvas,
  Size size,
  Rect plot,
  List<ChartPoint> points,
) {
  final count = points.length;
  if (count == 0) return;
  final groupWidth = plot.width / count;
  final maxLabels = (plot.width / 54).floor().clamp(2, count);
  final step = math.max(1, (count / maxLabels).ceil());
  final indices = <int>[];
  for (var i = 0; i < count; i += step) {
    if (i != 0 && count - 1 - i < step / 2 && i != count - 1) continue;
    indices.add(i);
  }
  if (indices.isNotEmpty && indices.last != count - 1) {
    final gap = count - 1 - indices.last;
    if (gap >= math.max(1, step ~/ 2)) {
      indices.add(count - 1);
    }
  }
  for (final i in indices) {
    final tp = TextPainter(
      text: TextSpan(
        text: points[i].label,
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w500,
          color: AppColors.secondary,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: count <= 7 ? groupWidth + 4 : groupWidth * step);
    final centerX = plot.left + groupWidth * (i + 0.5);
    var dx = centerX - tp.width / 2;
    dx = dx.clamp(0.0, math.max(0.0, size.width - tp.width));
    tp.paint(canvas, Offset(dx, plot.bottom + 8));
  }
}

// ---------------------------------------------------------------- bar chart

class SalesBarChart extends StatelessWidget {
  const SalesBarChart({
    super.key,
    required this.points,
    this.height = 220,
    this.emptyMessage = 'No sales in this period',
  });

  final List<ChartPoint> points;
  final double height;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final hasData = points.any((point) => point.value > 0);
    final maxValue = _niceMax(
      points.fold<double>(0, (max, p) => math.max(max, p.value)),
    );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _BarChartPainter(points: points, maxValue: maxValue),
            ),
          ),
          if (!hasData)
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.bar_chart_rounded,
                        size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter({required this.points, required this.maxValue});

  final List<ChartPoint> points;
  final double maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plot = _plotRect(size);
    _drawAxes(canvas, size, plot, maxValue);

    final count = points.length;
    final groupWidth = plot.width / count;
    final barWidth =
        math.min(22.0, groupWidth * (count >= 20 ? 0.45 : 0.36));
    for (var i = 0; i < count; i++) {
      final value = points[i].value;
      if (value <= 0) continue;
      var barHeight = (value / maxValue) * plot.height;
      if (barHeight < 4) barHeight = 4;
      final left =
          plot.left + groupWidth * i + (groupWidth - barWidth) / 2;
      final rect = Rect.fromLTWH(
        left,
        plot.bottom - barHeight,
        barWidth,
        barHeight,
      );
      final rrect = RRect.fromRectAndCorners(
        rect,
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
        bottomLeft: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      );
      final paint = Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF009688), Color(0xFF63CBC0)],
        ).createShader(rect);
      canvas.drawRRect(rrect, paint);
    }
    _drawXLabels(canvas, size, plot, points);
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.maxValue != maxValue;
  }
}

// --------------------------------------------------------------- line chart

class SalesLineChart extends StatelessWidget {
  const SalesLineChart({
    super.key,
    required this.points,
    this.height = 190,
    this.emptyMessage = 'No sales in this period',
  });

  final List<ChartPoint> points;
  final double height;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    final hasData = points.any((point) => point.value > 0);
    final maxValue = _niceMax(
      points.fold<double>(0, (max, p) => math.max(max, p.value)),
    );
    return SizedBox(
      height: height,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _LineChartPainter(points: points, maxValue: maxValue),
            ),
          ),
          if (!hasData)
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(color: AppColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.show_chart_rounded,
                        size: 16, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        emptyMessage,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({required this.points, required this.maxValue});

  final List<ChartPoint> points;
  final double maxValue;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final plot = _plotRect(size);
    _drawAxes(canvas, size, plot, maxValue);

    final count = points.length;
    final groupWidth = plot.width / count;
    final offsets = <Offset>[];
    for (var i = 0; i < count; i++) {
      final fraction = (points[i].value / maxValue).clamp(0.0, 1.0);
      offsets.add(
        Offset(
          plot.left + groupWidth * (i + 0.5),
          plot.bottom - plot.height * fraction,
        ),
      );
    }

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 1; i < offsets.length; i++) {
      linePath.lineTo(offsets[i].dx, offsets[i].dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(offsets.last.dx, plot.bottom)
      ..lineTo(offsets.first.dx, plot.bottom)
      ..close();
    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.primary.withValues(alpha: 0.22),
          AppColors.primary.withValues(alpha: 0.01),
        ],
      ).createShader(plot);
    canvas.drawPath(areaPath, areaPaint);

    final linePaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, linePaint);

    final dotPaint = Paint()..color = AppColors.primary;
    final innerPaint = Paint()..color = Colors.white;
    for (final offset in offsets) {
      canvas.drawCircle(offset, 3.4, dotPaint);
      canvas.drawCircle(offset, 1.3, innerPaint);
    }
    _drawXLabels(canvas, size, plot, points);
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) {
    return oldDelegate.points != points || oldDelegate.maxValue != maxValue;
  }
}

// -------------------------------------------------------------- donut chart

class CategoryDonut extends StatelessWidget {
  const CategoryDonut({
    super.key,
    required this.breakdown,
    this.size = 168,
    this.strokeWidth = 20,
  });

  final CategoryBreakdown breakdown;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final centerLabel = breakdown.isEmpty
        ? 'No data'
        : breakdown.isSales
            ? 'Total Sales'
            : breakdown.isCountFallback
                ? 'Total Tablets'
                : 'Stock Value';
    final centerValue = breakdown.isEmpty
        ? '—'
        : breakdown.isCountFallback
            ? breakdown.total.round().toString()
            : formatMoney(breakdown.total);

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              slices: breakdown.slices,
              total: breakdown.total,
              strokeWidth: strokeWidth,
            ),
          ),
          SizedBox(
            width: size * 0.56,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    centerValue,
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.text,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  centerLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.secondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.slices,
    required this.total,
    required this.strokeWidth,
  });

  final List<CategorySlice> slices;
  final double total;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final basePaint = Paint()
      ..color = const Color(0xFFEDF4F4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, basePaint);

    if (slices.isEmpty || total <= 0) return;
    var startAngle = -math.pi / 2;
    final gap = slices.length > 1 ? 0.045 : 0.0;
    for (final slice in slices) {
      final sweep = (slice.value / total) * math.pi * 2;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = slices.length > 1 ? StrokeCap.round : StrokeCap.butt;
      final drawSweep = math.max(0.02, sweep - gap);
      canvas.drawArc(rect, startAngle + gap / 2, drawSweep, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.slices != slices ||
        oldDelegate.total != total ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}

class CategoryLegend extends StatelessWidget {
  const CategoryLegend({
    super.key,
    required this.slices,
    required this.total,
  });

  final List<CategorySlice> slices;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final slice in slices)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4.5),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: slice.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    slice.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF374151),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${total <= 0 ? 0 : (slice.value / total * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
