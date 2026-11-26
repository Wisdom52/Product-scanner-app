import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../services/database_helper.dart';
import '../../services/import_service.dart';
import '../../../theme/app_colors.dart';

/// Comprehensive modal dialog for importing external product records (CSV, JSON)
/// into the central SQLite product database.
class ProductImportDialog extends StatefulWidget {
  final VoidCallback? onImportCompleted;

  const ProductImportDialog({super.key, this.onImportCompleted});

  static Future<ImportResult?> show(BuildContext context, {VoidCallback? onImportCompleted}) {
    return showDialog<ImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProductImportDialog(onImportCompleted: onImportCompleted),
    );
  }

  @override
  State<ProductImportDialog> createState() => _ProductImportDialogState();
}

class _ProductImportDialogState extends State<ProductImportDialog> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final TextEditingController _pasteController = TextEditingController();

  List<Product> _previewProducts = [];
  List<String> _parseWarnings = [];
  String _sourceDescription = '';

  bool _isPicking = false;
  bool _isImporting = false;
  bool _overwriteExisting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    setState(() {
      _isPicking = true;
      _errorMessage = null;
    });

    try {
      final parsed = await ImportService.instance.pickAndParseFile();
      if (!mounted) return;

      if (parsed != null) {
        setState(() {
          _previewProducts = parsed.products;
          _parseWarnings = parsed.warnings;
          _sourceDescription = '${parsed.fileName} (${parsed.fileType})';
          _isPicking = false;
        });
      } else {
        setState(() => _isPicking = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isPicking = false;
          _errorMessage = e.toString().replaceAll('Exception: ', '');
        });
      }
    }
  }

  void _parsePastedData() {
    final text = _pasteController.text.trim();
    if (text.isEmpty) {
      setState(() => _errorMessage = 'Please paste some CSV or JSON data first.');
      return;
    }

    setState(() {
      _errorMessage = null;
    });

    try {
      if (text.startsWith('[') || text.startsWith('{')) {
        final res = ImportService.instance.parseJson(text);
        setState(() {
          _previewProducts = res.products;
          _parseWarnings = res.warnings;
          _sourceDescription = 'Pasted JSON (${res.products.length} items)';
        });
      } else {
        final res = ImportService.instance.parseCsv(text);
        setState(() {
          _previewProducts = res.products;
          _parseWarnings = res.warnings;
          _sourceDescription = 'Pasted CSV (${res.products.length} items)';
        });
      }

      if (_previewProducts.isEmpty && _parseWarnings.isNotEmpty) {
        setState(() => _errorMessage = _parseWarnings.first);
      }
    } catch (e) {
      setState(() => _errorMessage = 'Failed to parse pasted data: $e');
    }
  }

  void _loadSampleCsv() {
    _pasteController.text = ImportService.sampleCsvTemplate;
    _parsePastedData();
  }

  void _loadSampleJson() {
    _pasteController.text = ImportService.sampleJsonTemplate;
    _parsePastedData();
  }

  void _clearSelection() {
    setState(() {
      _previewProducts = [];
      _parseWarnings = [];
      _sourceDescription = '';
      _errorMessage = null;
    });
  }

  Future<void> _runImport() async {
    if (_previewProducts.isEmpty) {
      setState(() => _errorMessage = 'No valid products to import.');
      return;
    }

    setState(() {
      _isImporting = true;
      _errorMessage = null;
    });

    try {
      final result = await ImportService.instance.executeImport(
        products: _previewProducts,
        overwriteExisting: _overwriteExisting,
      );

      if (!mounted) return;

      widget.onImportCompleted?.call();
      Navigator.pop(context, result);
      _showSuccessDialog(result);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isImporting = false;
          _errorMessage = 'Import failed: $e';
        });
      }
    }
  }

  void _showSuccessDialog(ImportResult result) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: AppColors.tagGreenBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, color: AppColors.tagGreenText, size: 22),
            ),
            const SizedBox(width: 10),
            const Text('Import Complete', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Successfully processed ${result.totalRows} product records into the SQLite database.',
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            _buildResultStat(
              icon: Icons.add_circle_outline,
              color: AppColors.tagGreenText,
              label: 'New products added',
              value: '${result.insertedCount}',
            ),
            const SizedBox(height: 8),
            _buildResultStat(
              icon: Icons.sync,
              color: AppColors.secondary,
              label: 'Existing products updated',
              value: '${result.updatedCount}',
            ),
            const SizedBox(height: 8),
            _buildResultStat(
              icon: Icons.remove_circle_outline,
              color: AppColors.textMuted,
              label: 'Duplicates skipped',
              value: '${result.skippedCount}',
            ),
            if (result.errorMessages.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${result.errorMessages.length} rows had errors and were skipped.',
                  style: const TextStyle(fontSize: 11, color: AppColors.error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _buildResultStat({
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textPrimary))),
        Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: color)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: 600,
        constraints: const BoxConstraints(maxHeight: 720),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.borderDefault)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.tagCoralBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.file_download_outlined, color: AppColors.primary, size: 24),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Import External Products',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        Text(
                          'Load product details from CSV or JSON into SQLite',
                          style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.textMuted),
                    onPressed: _isImporting ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
            ),

            // Source Selector Tabs
            if (_previewProducts.isEmpty) ...[
              Container(
                decoration: const BoxDecoration(
                  color: AppColors.surfaceContainerLow,
                  border: Border(bottom: BorderSide(color: AppColors.borderDefault)),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicatorColor: AppColors.primary,
                  labelColor: AppColors.primary,
                  unselectedLabelColor: AppColors.textSecondary,
                  labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                  tabs: const [
                    Tab(icon: Icon(Icons.folder_open_rounded, size: 18), text: 'Pick File'),
                    Tab(icon: Icon(Icons.paste_rounded, size: 18), text: 'Paste Data / Samples'),
                  ],
                ),
              ),
            ],

            // Body
            Expanded(
              child: _previewProducts.isNotEmpty
                  ? _buildPreviewView()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildFilePickerTab(),
                        _buildPasteTab(),
                      ],
                    ),
            ),

            // Error display if any
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                color: AppColors.errorBg,
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, size: 16, color: AppColors.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(fontSize: 12, color: AppColors.error, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),

            // Bottom Actions Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.borderDefault)),
                color: Colors.white,
              ),
              child: Row(
                children: [
                  if (_previewProducts.isNotEmpty)
                    TextButton.icon(
                      onPressed: _isImporting ? null : _clearSelection,
                      icon: const Icon(Icons.arrow_back, size: 16),
                      label: const Text('Choose Different File'),
                      style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: _isImporting ? null : () => Navigator.pop(context),
                    child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                  ),
                  const SizedBox(width: 10),
                  ElevatedButton.icon(
                    onPressed: (_previewProducts.isEmpty || _isImporting) ? null : _runImport,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    icon: _isImporting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.download_done_rounded, size: 18),
                    label: Text(
                      _isImporting ? 'Importing...' : 'Commit to SQLite (${_previewProducts.length})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 1: File Picker ───────────────────────────────────────────────────────

  Widget _buildFilePickerTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          GestureDetector(
            onTap: _isPicking ? null : _pickFile,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              decoration: BoxDecoration(
                color: AppColors.tagCoralBg.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.4),
                  width: 1.5,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: _isPicking
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary),
                          )
                        : const Icon(Icons.file_upload_outlined, size: 30, color: AppColors.primary),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Select CSV or JSON File',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Tap to browse device storage (.csv, .json, .txt)',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderDefault),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.info_outline, size: 16, color: AppColors.primary),
                    SizedBox(width: 6),
                    Text('Supported CSV Format', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  ],
                ),
                SizedBox(height: 6),
                Text(
                  'Columns: Barcode, Product Name, Brand, Category, Unit / Package Size\n'
                  'Header row is automatically detected. Missing fields default to sensible FMCG classifications.',
                  style: TextStyle(fontSize: 11, color: AppColors.textSecondary, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 2: Paste / Samples ──────────────────────────────────────────────────

  Widget _buildPasteTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Paste CSV or JSON Content', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: _loadSampleCsv,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Sample CSV', style: TextStyle(fontSize: 11)),
                  ),
                  const SizedBox(width: 6),
                  OutlinedButton(
                    onPressed: _loadSampleJson,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Sample JSON', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _pasteController,
            maxLines: 8,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(
              hintText: 'Paste comma-separated values or JSON array here...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _parsePastedData,
              icon: const Icon(Icons.table_view_outlined, size: 18),
              label: const Text('Parse & Preview Records', style: TextStyle(fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.secondary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Preview View ────────────────────────────────────────────────────────────

  Widget _buildPreviewView() {
    return Column(
      children: [
        // Summary & Conflict Toggle Banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          color: AppColors.surfaceContainerLow,
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.tagGreenBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, size: 14, color: AppColors.tagGreenText),
                        const SizedBox(width: 4),
                        Text(
                          '${_previewProducts.length} Products Found',
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.tagGreenText),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _sourceDescription,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Conflict Toggle
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppColors.borderDefault),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Overwrite existing barcodes?',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            _overwriteExisting
                                ? 'Existing items will be updated with file details'
                                : 'Existing items will be safely skipped (preserved)',
                            style: TextStyle(
                              fontSize: 10,
                              color: _overwriteExisting ? AppColors.primary : AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _overwriteExisting,
                      activeTrackColor: AppColors.primary,
                      onChanged: (val) => setState(() => _overwriteExisting = val),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // Table Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Colors.grey.shade100,
          child: const Row(
            children: [
              SizedBox(width: 120, child: Text('BARCODE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
              Expanded(flex: 3, child: Text('PRODUCT NAME', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
              Expanded(flex: 2, child: Text('BRAND', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
              Expanded(flex: 2, child: Text('CATEGORY', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
              SizedBox(width: 80, child: Text('SIZE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
            ],
          ),
        ),

        // Product rows
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.zero,
            itemCount: _previewProducts.length,
            separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.borderDefault),
            itemBuilder: (ctx, idx) {
              final p = _previewProducts[idx];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 120,
                      child: Text(
                        p.barcode,
                        style: const TextStyle(fontFamily: 'monospace', fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        p.name,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        p.brand,
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        p.category,
                        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      ),
                    ),
                    SizedBox(
                      width: 80,
                      child: Text(
                        p.unitSize,
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

