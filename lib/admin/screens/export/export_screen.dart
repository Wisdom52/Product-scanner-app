import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import '../../services/catalog_service.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../products/product_import_dialog.dart';

class ExportScreen extends StatefulWidget {
  const ExportScreen({super.key});

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  int _totalProducts = 0;
  int _totalCategories = 0;
  int _totalShops = 0;
  bool _isLoading = true;
  bool _isExporting = false;

  XFile? _lastExportedFile;
  String? _lastExportedType;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    try {
      final totalP = await CatalogService.instance.getTotalProductsCount();
      final totalC = await CatalogService.instance.getTotalCategoriesCount();
      final totalS = await CatalogService.instance.getShopsCount();
      if (mounted) {
        setState(() {
          _totalProducts = totalP;
          _totalCategories = totalC;
          _totalShops = totalS;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _exportCsv({bool shareImmediately = false}) async {
    setState(() => _isExporting = true);
    try {
      final file = await ExportService.instance.exportToCsv(
        products: await CatalogService.instance.getProducts(),
      );
      setState(() {
        _lastExportedFile = file;
        _lastExportedType = 'CSV';
        _isExporting = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Exported CSV to: ${file.name}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      if (shareImmediately) {
        await ExportService.instance.shareFile(file, subject: 'StockPulse Product Catalog (CSV)');
      }
    } catch (e) {
      setState(() => _isExporting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Export failed: $e'),
          ),
        );
      }
    }
  }

  Future<void> _exportJson({bool shareImmediately = false}) async {
    setState(() => _isExporting = true);
    try {
      final file = await ExportService.instance.exportToJson(
        products: await CatalogService.instance.getProducts(),
      );
      setState(() {
        _lastExportedFile = file;
        _lastExportedType = 'JSON';
        _isExporting = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.secondary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Exported JSON backup to: ${file.name}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      if (shareImmediately) {
        await ExportService.instance.shareFile(file, subject: 'StockPulse Database Backup (JSON)');
      }
    } catch (e) {
      setState(() => _isExporting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Backup failed: $e'),
          ),
        );
      }
    }
  }

  Future<void> _exportShopsCsv({bool shareImmediately = false}) async {
    setState(() => _isExporting = true);
    try {
      final file = await ExportService.instance.exportShopsDirectoryToCsv(
        await CatalogService.instance.getShops(),
        requestCounts: await CatalogService.instance.getRequestCountsByShop(),
      );
      setState(() {
        _lastExportedFile = file;
        _lastExportedType = 'Shops Directory CSV';
        _isExporting = false;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.secondary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Exported Shops Directory to: ${file.name}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      if (shareImmediately) {
        await ExportService.instance.shareFile(file, subject: 'StockPulse Shops Directory (CSV)');
      }
    } catch (e) {
      setState(() => _isExporting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.error,
            content: Text('Shops export failed: $e'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'Data Sync & Backup',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Import external products',
            icon: const Icon(Icons.file_download_outlined, size: 22),
            onPressed: () => ProductImportDialog.show(
              context,
              onImportCompleted: () => _loadStats(),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Overview Telemetry Card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppColors.tagCoralBg.withValues(alpha: 0.6),
                          Colors.white,
                          AppColors.tagAmberBg.withValues(alpha: 0.4),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.storage_rounded, size: 18, color: AppColors.primary),
                                SizedBox(width: 6),
                                Text(
                                  'DATABASE TELEMETRY',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(9999),
                                border: Border.all(color: AppColors.borderDefault),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: const BoxDecoration(
                                      color: AppColors.tagGreenText,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text(
                                    'OFFLINE READY',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.tagGreenText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Export Product Database',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Save a portable snapshot of all products for backup, offline storage, or spreadsheet use.',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTelemetryChip('$_totalProducts', 'Products'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildTelemetryChip('$_totalCategories', 'Categories'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildTelemetryChip('$_totalShops', 'Shops'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'IMPORT EXTERNAL PRODUCTS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Import External Products Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3), width: 1.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color.fromRGBO(19, 27, 46, 0.02),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.tagCoralBg,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(Icons.file_download_outlined, color: AppColors.primary, size: 24),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Import External Catalog',
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                  ),
                                  const SizedBox(height: 2),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.tagCoralBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'CSV / JSON Ingestion',
                                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Bulk import external FMCG products into the master SQLite database from device storage (.csv, .json) or clipboard text with duplicate resolution.',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () => ProductImportDialog.show(
                              context,
                              onImportCompleted: () => _loadStats(),
                            ),
                            icon: const Icon(Icons.upload_file_rounded, size: 18),
                            label: const Text('Open Product Importer', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  const Text(
                    'EXPORT FORMATS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Option 1: CSV Spreadsheet (.csv)
                  _buildFormatCard(
                    icon: Icons.table_chart_outlined,
                    iconBg: AppColors.tagCoralBg,
                    iconColor: AppColors.primary,
                    title: 'CSV Spreadsheet (.csv)',
                    badge: 'RFC 4180',
                    badgeBg: AppColors.surfaceContainerLow,
                    badgeText: AppColors.textPrimary,
                    description: 'Tabular spreadsheet with all 5 product fields. Opens directly in Microsoft Excel, Google Sheets, or LibreOffice.',
                    onExport: () => _exportCsv(shareImmediately: false),
                    onShare: () => _exportCsv(shareImmediately: true),
                    buttonColor: AppColors.primary,
                  ),

                  const SizedBox(height: 16),

                  // Option 2: JSON Backup (.json)
                  _buildFormatCard(
                    icon: Icons.code_rounded,
                    iconBg: AppColors.tagVioletBg,
                    iconColor: AppColors.secondary,
                    title: 'JSON Database Backup (.json)',
                    badge: 'Full Schema',
                    badgeBg: AppColors.tagVioletBg,
                    badgeText: AppColors.secondary,
                    description: 'Structured raw JSON export containing all fields and timestamps for developer migration or database restoration.',
                    onExport: () => _exportJson(shareImmediately: false),
                    onShare: () => _exportJson(shareImmediately: true),
                    buttonColor: AppColors.secondary,
                  ),

                  const SizedBox(height: 16),

                  // Option 3: Shops Directory (.csv)
                  _buildFormatCard(
                    icon: Icons.storefront_outlined,
                    iconBg: AppColors.tagAmberBg,
                    iconColor: AppColors.tagAmberText,
                    title: 'Shops Directory (.csv)',
                    badge: 'Multi-Shop',
                    badgeBg: AppColors.tagAmberBg,
                    badgeText: AppColors.tagAmberText,
                    description: 'Directory of registered shops: owner contacts, locations, currency, branches and product requests sent. Shop sales and stock stay private.',
                    onExport: () => _exportShopsCsv(shareImmediately: false),
                    onShare: () => _exportShopsCsv(shareImmediately: true),
                    buttonColor: AppColors.tagAmberText,
                  ),

                  const SizedBox(height: 24),

                  // Last Export summary if available
                  if (_lastExportedFile != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.borderDefault),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.file_present_rounded, color: AppColors.primary, size: 20),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Last Generated $_lastExportedType',
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                                icon: const Icon(Icons.share_rounded, size: 16),
                                label: const Text('Share File', style: TextStyle(fontSize: 12)),
                                onPressed: () {
                                  ExportService.instance.shareFile(_lastExportedFile!);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _lastExportedFile!.name,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 32),
                ],
              ),
            ),
    );
  }

  Widget _buildTelemetryChip(String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormatCard({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String badge,
    required Color badgeBg,
    required Color badgeText,
    required String description,
    required VoidCallback onExport,
    required VoidCallback onShare,
    required Color buttonColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderDefault, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(19, 27, 46, 0.02),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: badgeText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isExporting ? null : onExport,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Save Local'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: buttonColor),
                  onPressed: _isExporting ? null : onShare,
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Share File'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
