import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/excel_service.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../utils/stock_utils.dart';
import '../widgets/common.dart';
import '../widgets/stat_card.dart';

final DateFormat _uploadTimeFormat = DateFormat('dd MMM, hh:mm a');

class InwardScreen extends StatefulWidget {
  const InwardScreen({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<InwardScreen> createState() => _InwardScreenState();
}

class _UploadRecord {
  const _UploadRecord({
    required this.fileName,
    required this.result,
    required this.time,
  });

  final String fileName;
  final ImportResult result;
  final DateTime time;
}

class _InwardScreenState extends State<InwardScreen> {
  final TextEditingController _stockSearch = TextEditingController();

  List<InwardRow>? _preview;
  ImportResult? _result;
  String? _fileName;
  String _search = '';
  bool _busy = false;
  final List<_UploadRecord> _uploads = [];

  @override
  void dispose() {
    _stockSearch.dispose();
    super.dispose();
  }

  Future<void> _downloadTemplate() async {
    try {
      final bytes = ExcelService.buildInwardTemplate();
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Save inward Excel template',
        fileName: 'inward_template.xlsx',
        bytes: bytes,
        mimeType:
            'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      if (uri == null) return;
      String target;
      try {
        target = uri.toFilePath();
      } catch (_) {
        target = uri.toString();
      }
      if (mounted) {
        showAppMessage(context, 'Template saved to $target');
      }
    } catch (e) {
      if (mounted) {
        showAppMessage(context, 'Could not save template: $e', isError: true);
      }
    }
  }

  Future<void> _pickFile() async {
    try {
      final files = await FilePicker.pickFiles(
        dialogTitle: 'Select the filled inward Excel file',
        type: FileType.custom,
        allowedExtensions: ['xlsx'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final bytes = await file.readAsBytes();
      final rows = ExcelService.parseInward(bytes);
      if (!mounted) return;
      setState(() {
        _preview = rows;
        _result = null;
        _fileName = file.name;
      });
    } catch (e) {
      if (mounted) {
        showAppMessage(context, '$e', isError: true);
      }
    }
  }

  Future<void> _import() async {
    final rows = _preview;
    if (rows == null) return;
    final state = context.read<AppState>();
    final fileName = _fileName ?? 'inward.xlsx';
    setState(() => _busy = true);
    try {
      final result = await state.importInward(rows);
      if (!mounted) return;
      setState(() {
        _result = result;
        _uploads.insert(
          0,
          _UploadRecord(
            fileName: fileName,
            result: result,
            time: DateTime.now(),
          ),
        );
        _preview = null;
        _fileName = null;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showAppMessage(context, 'Import failed: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final query = _search.trim().toLowerCase();
    final products = query.isEmpty
        ? state.products
        : state.products
            .where((product) =>
                product.name.toLowerCase().contains(query) ||
                (product.code.isNotEmpty &&
                    product.code.toLowerCase().contains(query)))
            .toList();
    final preview = _preview;
    final validCount =
        preview == null ? 0 : preview.where((row) => row.isValid).length;
    final problemCount = preview == null ? 0 : preview.length - validCount;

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
                title: 'Inward',
                subtitle: 'Bulk add tablets to stock using the Excel template',
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final one = _StepCard(
                        tone: kpiMintTone,
                        stepLabel: 'STEP 1',
                        icon: Icons.download_outlined,
                        title: 'Download Template',
                        description:
                            'The template has columns for Medicine Name, Tablet Code, Batch No, HSN, Expiry, Qty, Free, GST % and Price (MRP). Supplier invoice sheets with Exp, Rate, MRP, HSN or GST % columns also work. Keep the header row unchanged.',
                        action: OutlinedButton.icon(
                          onPressed: _busy ? null : _downloadTemplate,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('Download Excel template'),
                        ),
                      );
                      final two = _StepCard(
                        tone: kpiBlueTone,
                        stepLabel: 'STEP 2',
                        icon: Icons.upload_file_outlined,
                        title: 'Upload Filled File',
                        description:
                            'Rows are matched by tablet code (or name when the code is empty). Existing tablets get a stock top-up and new tablets are created. Stock is added, never replaced.',
                        action: FilledButton.icon(
                          onPressed: _busy ? null : _pickFile,
                          icon:
                              const Icon(Icons.upload_file_outlined, size: 18),
                          label: const Text('Upload Excel file'),
                        ),
                      );
                      if (constraints.maxWidth < 680) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            one,
                            const SizedBox(height: 14),
                            two,
                          ],
                        );
                      }
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: one),
                            const SizedBox(width: 16),
                            Expanded(child: two),
                          ],
                        ),
                      );
                    },
                  ),
                  if (_result != null) ...[
                    const SizedBox(height: 16),
                    _ImportResultCard(
                      result: _result!,
                      onDismiss: () => setState(() => _result = null),
                    ),
                  ],
                  if (_uploads.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _RecentUploadsCard(uploads: _uploads),
                  ],
                  if (preview != null) ...[
                    const SizedBox(height: 16),
                    AppCard(
                      padding: EdgeInsets.all(compact ? 14 : 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SectionTitle(
                            'Preview',
                            trailing: TextButton(
                              onPressed: _busy
                                  ? null
                                  : () => setState(() {
                                        _preview = null;
                                        _fileName = null;
                                      }),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Row(
                            children: [
                              const Icon(Icons.description_outlined,
                                  size: 14, color: AppColors.secondary),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  _fileName ?? 'inward.xlsx',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.text,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              StatusPill(
                                label: '$validCount ready to import',
                                color: AppColors.success,
                                icon: Icons.check_circle_outline_rounded,
                              ),
                              if (problemCount > 0)
                                StatusPill(
                                  label:
                                      '$problemCount row${problemCount == 1 ? '' : 's'} with problems',
                                  color: AppColors.warning,
                                  icon: Icons.warning_amber_rounded,
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (preview.isEmpty)
                            const EmptyHint(
                              icon: Icons.table_chart_outlined,
                              title: 'No rows to preview',
                              message:
                                  'Fill the template below the header row and upload it again.',
                            )
                          else
                            LayoutBuilder(
                              builder: (context, constraints) {
                                if (constraints.maxWidth < 650) {
                                  return _PreviewCards(rows: preview);
                                }
                                return _PreviewTable(rows: preview);
                              },
                            ),
                          const SizedBox(height: 16),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: FilledButton.icon(
                              onPressed:
                                  _busy || validCount == 0 ? null : _import,
                              icon: const Icon(Icons.inventory_2_outlined,
                                  size: 18),
                              label: Text(
                                _busy
                                    ? 'Importing...'
                                    : 'Import $validCount row${validCount == 1 ? '' : 's'}',
                              ),
                            ),
                          ),
                          if (problemCount > 0) ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Rows with problems are skipped; valid rows are still imported.',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  AppCard(
                    padding: EdgeInsets.all(compact ? 14 : 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SectionTitle(
                          'Current Stock',
                          trailing: StatusPill(
                            label:
                                '${state.products.length} tablet${state.products.length == 1 ? '' : 's'}',
                          ),
                        ),
                        const SizedBox(height: 12),
                        AppSearchField(
                          key: const ValueKey('inward-stock-search'),
                          controller: _stockSearch,
                          hintText: 'Search stock by name or code...',
                          onChanged: (value) => setState(() => _search = value),
                          onClear: () {
                            _stockSearch.clear();
                            setState(() => _search = '');
                          },
                        ),
                        const SizedBox(height: 12),
                        if (state.products.isEmpty)
                          const EmptyHint(
                            icon: Icons.inventory_2_outlined,
                            title: 'No tablets in stock',
                            message:
                                'Download the template, fill your tablets and upload it to add stock.',
                          )
                        else if (products.isEmpty)
                          const EmptyHint(
                            icon: Icons.search_off_rounded,
                            title: 'No tablets found',
                            message: 'Try a different tablet name or code.',
                          )
                        else
                          LayoutBuilder(
                            builder: (context, constraints) {
                              if (constraints.maxWidth < 700) {
                                return _StockCards(products: products);
                              }
                              return _StockTable(products: products);
                            },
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

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.tone,
    required this.stepLabel,
    required this.icon,
    required this.title,
    required this.description,
    required this.action,
  });

  final KpiTone tone;
  final String stepLabel;
  final IconData icon;
  final String title;
  final String description;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      color: tone.bg,
      borderColor: tone.border,
      padding: const EdgeInsets.all(18),
      shadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SoftIconBox(
                icon: icon,
                color: tone.fg,
                background: tone.iconBg,
                size: 44,
                iconSize: 21,
                radius: 13,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      stepLabel,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: tone.fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      softWrap: true,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.text,
                        letterSpacing: -0.2,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            softWrap: true,
            style: const TextStyle(
              fontSize: 12,
              height: 1.5,
              color: Color(0xFF475569),
            ),
          ),
          const SizedBox(height: 14),
          action,
        ],
      ),
    );
  }
}

class _ImportResultCard extends StatelessWidget {
  const _ImportResultCard({required this.result, required this.onDismiss});

  final ImportResult result;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final hasErrors = result.errors.isNotEmpty;
    return AppCard(
      color: hasErrors ? const Color(0xFFFFFBEB) : const Color(0xFFF0FDF4),
      borderColor:
          hasErrors ? const Color(0xFFFDE68A) : const Color(0xFFBBF7D0),
      shadow: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                hasErrors
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_rounded,
                color: hasErrors
                    ? const Color(0xFFB45309)
                    : const Color(0xFF15803D),
                size: 21,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'Import finished · ${result.added} new, ${result.updated} updated',
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.text,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Dismiss result',
                onPressed: onDismiss,
                icon: const Icon(Icons.close_rounded,
                    size: 18, color: Color(0xFF64748B)),
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          if (hasErrors) ...[
            const SizedBox(height: 6),
            for (final error in result.errors)
              Padding(
                padding: const EdgeInsets.only(bottom: 4, left: 30),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 5),
                      child:
                          Icon(Icons.circle, size: 4, color: Color(0xFFB45309)),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        error,
                        softWrap: true,
                        style: const TextStyle(
                          fontSize: 11.5,
                          height: 1.4,
                          color: Color(0xFF92400E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _RecentUploadsCard extends StatelessWidget {
  const _RecentUploadsCard({required this.uploads});

  final List<_UploadRecord> uploads;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle(
            'Recent Uploads',
            trailing: StatusPill(
              label: 'This session',
              icon: Icons.history_rounded,
            ),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < uploads.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _UploadRow(record: uploads[i]),
          ],
        ],
      ),
    );
  }
}

class _UploadRow extends StatelessWidget {
  const _UploadRow({required this.record});

  final _UploadRecord record;

  @override
  Widget build(BuildContext context) {
    final result = record.result;
    final hasErrors = result.errors.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SoftIconBox(
            icon: Icons.description_outlined,
            size: 38,
            iconSize: 18,
            radius: 11,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_uploadTimeFormat.format(record.time)} · ${result.added} added · ${result.updated} updated',
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.35,
                    color: AppColors.secondary,
                  ),
                ),
                if (hasErrors) ...[
                  const SizedBox(height: 3),
                  Text(
                    '${result.errors.length} row${result.errors.length == 1 ? '' : 's'} skipped',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusPill(
            label: hasErrors ? 'Partial' : 'Imported',
            color: hasErrors ? AppColors.warning : AppColors.success,
            icon: hasErrors
                ? Icons.warning_amber_rounded
                : Icons.check_circle_outline_rounded,
          ),
        ],
      ),
    );
  }
}

class _PreviewCards extends StatelessWidget {
  const _PreviewCards({required this.rows});

  final List<InwardRow> rows;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _PreviewCard(row: rows[i]),
        ],
      ],
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.row});

  final InwardRow row;

  @override
  Widget build(BuildContext context) {
    final valid = row.isValid;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: valid ? const Color(0xFFF8FBFC) : const Color(0xFFFFFBF5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: valid ? AppColors.border : const Color(0xFFFDE3C4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '#${row.rowNumber}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  row.name.isEmpty ? '(no name)' : row.name,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: valid ? 'Ready' : 'Problem',
                color: valid ? AppColors.success : AppColors.danger,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (row.code.isNotEmpty)
                _MiniPill(
                  label: 'Code ${row.code}',
                  color: AppColors.primaryDark,
                ),
              if (row.batch.isNotEmpty)
                _MiniPill(
                  label: 'Batch ${row.batch}',
                  color: AppColors.secondary,
                ),
              if (row.hsn.isNotEmpty)
                _MiniPill(
                  label: 'HSN ${row.hsn}',
                  color: AppColors.secondary,
                ),
              if (row.gst != null)
                _MiniPill(
                  label: 'GST ${formatPercent(row.gst!)}',
                  color: AppColors.secondary,
                ),
              if (row.freeQty > 0)
                _MiniPill(
                  label: 'Free ${row.freeQty} (in Qty)',
                  color: AppColors.secondary,
                ),
              _MiniPill(
                label: 'Qty ${row.qty}',
                color: AppColors.primaryDark,
              ),
              _MiniPill(
                label: formatMoney(row.price),
                color: AppColors.secondary,
              ),
            ],
          ),
          if (!valid) ...[
            const SizedBox(height: 7),
            Text(
              row.error ?? 'Invalid row',
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.4,
                color: AppColors.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PreviewTable extends StatelessWidget {
  const _PreviewTable({required this.rows});

  final List<InwardRow> rows;

  static const TextStyle _headerStyle = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    color: AppColors.secondary,
    letterSpacing: 0.4,
  );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF2F8F8),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Row(
            children: [
              SizedBox(
                width: 36,
                child: Text('ROW', style: _headerStyle),
              ),
              Expanded(flex: 4, child: Text('TABLET', style: _headerStyle)),
              SizedBox(
                width: 48,
                child: Text('QTY', style: _headerStyle),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  'PRICE',
                  textAlign: TextAlign.right,
                  style: _headerStyle,
                ),
              ),
              SizedBox(width: 12),
              Expanded(flex: 2, child: Text('STATUS', style: _headerStyle)),
            ],
          ),
        ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _PreviewTableRow(row: rows[i]),
        ],
      ],
    );
  }
}

class _PreviewTableRow extends StatelessWidget {
  const _PreviewTableRow({required this.row});

  final InwardRow row;

  @override
  Widget build(BuildContext context) {
    final valid = row.isValid;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      color: valid ? Colors.transparent : const Color(0xFFFFFBF5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '${row.rowNumber}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
            ),
          ),
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.name.isEmpty ? '(no name)' : row.name,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.3,
                  ),
                ),
                if (row.code.isNotEmpty ||
                    row.batch.isNotEmpty ||
                    row.hsn.isNotEmpty ||
                    row.gst != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (row.code.isNotEmpty) 'Code ${row.code}',
                      if (row.batch.isNotEmpty) 'Batch ${row.batch}',
                      if (row.hsn.isNotEmpty) 'HSN ${row.hsn}',
                      if (row.gst != null) 'GST ${formatPercent(row.gst!)}',
                    ].join(' · '),
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              '${row.qty}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMoney(row.price),
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.text,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  valid ? 'Ready' : 'Problem',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: valid ? AppColors.success : AppColors.danger,
                  ),
                ),
                if (!valid) ...[
                  const SizedBox(height: 2),
                  Text(
                    row.error ?? 'Invalid row',
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 10.5,
                      height: 1.35,
                      color: AppColors.danger,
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

class _MiniPill extends StatelessWidget {
  const _MiniPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

class _StockCards extends StatelessWidget {
  const _StockCards({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < products.length; i++) ...[
          if (i > 0) const Divider(height: 1),
          _StockCard(product: products[i]),
        ],
      ],
    );
  }
}

class _StockCard extends StatelessWidget {
  const _StockCard({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final low = isLowStock(product);
    final near = isNearExpiry(product);
    final meta = [
      if (product.code.isNotEmpty) 'Code ${product.code}',
      if (product.batch.isNotEmpty) 'Batch ${product.batch}',
      if (product.hsn.isNotEmpty) 'HSN ${product.hsn}',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SoftIconBox(
            icon: Icons.medication_outlined,
            size: 38,
            iconSize: 19,
            radius: 12,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  softWrap: true,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.text,
                    height: 1.3,
                  ),
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    softWrap: true,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.secondary,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _MiniPill(
                      label: formatMoney(product.price),
                      color: AppColors.primaryDark,
                    ),
                    _MiniPill(
                      label: 'GST ${formatPercent(product.gst)}',
                      color: AppColors.secondary,
                    ),
                    _MiniPill(
                      label: 'Stock ${product.stock}',
                      color: low ? AppColors.danger : AppColors.primaryDark,
                    ),
                    _MiniPill(
                      label: formatExpiryDisplay(product.expiry),
                      color: near ? AppColors.warning : AppColors.secondary,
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

class _StockTable extends StatelessWidget {
  const _StockTable({required this.products});

  final List<Product> products;

  static const TextStyle _headerStyle = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w800,
    color: AppColors.secondary,
    letterSpacing: 0.4,
  );

  @override
  Widget build(BuildContext context) {
    const minWidth = 900.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final table = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F8F8),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Row(
                children: [
                  Expanded(
                    flex: 4,
                    child: Text('TABLET', style: _headerStyle),
                  ),
                  Expanded(flex: 2, child: Text('CODE', style: _headerStyle)),
                  Expanded(flex: 2, child: Text('BATCH', style: _headerStyle)),
                  Expanded(flex: 2, child: Text('HSN', style: _headerStyle)),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'PRICE',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 1,
                    child: Text(
                      'GST',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 1,
                    child: Text(
                      'STOCK',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      'EXPIRY',
                      textAlign: TextAlign.right,
                      style: _headerStyle,
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < products.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              _StockTableRow(product: products[i]),
            ],
          ],
        );
        if (constraints.maxWidth < minWidth) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: minWidth, child: table),
          );
        }
        return table;
      },
    );
  }
}

class _StockTableRow extends StatelessWidget {
  const _StockTableRow({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context) {
    final low = isLowStock(product);
    final near = isNearExpiry(product);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              product.name,
              softWrap: true,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.text,
                height: 1.3,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.code.isEmpty ? '—' : product.code,
              softWrap: true,
              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.batch.isEmpty ? '—' : product.batch,
              softWrap: true,
              style: const TextStyle(fontSize: 12, color: AppColors.secondary),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              product.hsn.isEmpty ? '—' : product.hsn,
              softWrap: true,
              style: const TextStyle(fontSize: 12, color: AppColors.secondary),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatMoney(product.price),
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              formatPercent(product.gst),
              textAlign: TextAlign.right,
              softWrap: true,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.secondary,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: Text(
              '${product.stock}',
              textAlign: TextAlign.right,
              softWrap: true,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: low ? AppColors.danger : AppColors.text,
              ),
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              formatExpiryDisplay(product.expiry),
              textAlign: TextAlign.right,
              softWrap: true,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: near ? AppColors.warning : AppColors.secondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
