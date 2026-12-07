import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../../widgets/admin_ui.dart';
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
      AdminAuthService.instance.logAction('export.catalog_csv', 'export', summary: file.name);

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
      AdminAuthService.instance.logAction('export.catalog_json', 'export', summary: file.name);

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
      AdminAuthService.instance.logAction('export.shops_csv', 'export', summary: file.name);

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

  void _openImporter() => ProductImportDialog.show(context, onImportCompleted: () {
        AdminAuthService.instance.logAction('import.products', 'export', summary: 'Bulk product import');
        _loadStats();
      });

  bool get _canImport => AdminAuthService.instance.canEditCatalog;

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    return AdminPage(
      title: 'Backup & Data',
      subtitle: 'Export the master catalog and shops directory, or bulk-import products',
      onRefresh: _loadStats,
      actions: [
        AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: _loadStats),
        if (_canImport)
          AdminButton(label: 'Import Products', icon: Icons.upload_file_rounded, primary: true, onPressed: _openImporter),
      ],
      compactActions: [
        if (_canImport)
          IconButton(tooltip: 'Import products', icon: const Icon(Icons.upload_file_rounded), onPressed: _openImporter),
      ],
      body: _isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AdminGrid(
                  minTileWidth: compact ? 150 : 220,
                  maxColumns: 3,
                  spacing: compact ? 12 : 16,
                  children: [
                    KpiCard(
                      label: 'Products',
                      value: '$_totalProducts',
                      footnote: 'Rows in a catalog export',
                      icon: Icons.inventory_2_rounded,
                      color: AppColors.emeraldPrimary,
                      dense: compact,
                    ),
                    KpiCard(
                      label: 'Categories',
                      value: '$_totalCategories',
                      footnote: 'Distinct product groups',
                      icon: Icons.category_rounded,
                      color: AppColors.tagVioletText,
                      dense: compact,
                    ),
                    KpiCard(
                      label: 'Shops',
                      value: '$_totalShops',
                      footnote: 'Rows in a directory export',
                      icon: Icons.storefront_rounded,
                      color: AppColors.amberDark,
                      dense: compact,
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _sectionLabel('Export formats'),
                const SizedBox(height: 12),
                AdminGrid(
                  minTileWidth: 300,
                  maxColumns: 3,
                  children: [
                    _buildFormatCard(
                      icon: Icons.table_chart_outlined,
                      iconBg: AppColors.shopBgLight,
                      iconColor: AppColors.emeraldPrimary,
                      title: 'Catalog Spreadsheet',
                      badge: '.csv · RFC 4180',
                      badgeBg: AppColors.surfaceContainerHigh,
                      badgeText: AppColors.textSecondary,
                      description: 'All products with their five catalog fields. Opens in Excel, Google Sheets or LibreOffice.',
                      onExport: () => _exportCsv(shareImmediately: false),
                      onShare: () => _exportCsv(shareImmediately: true),
                      buttonColor: AppColors.emeraldPrimary,
                    ),
                    _buildFormatCard(
                      icon: Icons.code_rounded,
                      iconBg: AppColors.tagVioletBg,
                      iconColor: AppColors.tagVioletText,
                      title: 'Catalog Backup',
                      badge: '.json · Full schema',
                      badgeBg: AppColors.tagVioletBg,
                      badgeText: AppColors.tagVioletText,
                      description: 'Every field and timestamp, for restoring the catalog or migrating it to another system.',
                      onExport: () => _exportJson(shareImmediately: false),
                      onShare: () => _exportJson(shareImmediately: true),
                      buttonColor: AppColors.tagVioletText,
                    ),
                    _buildFormatCard(
                      icon: Icons.storefront_outlined,
                      iconBg: AppColors.tagAmberBg,
                      iconColor: AppColors.tagAmberText,
                      title: 'Shops Directory',
                      badge: '.csv · Directory only',
                      badgeBg: AppColors.tagAmberBg,
                      badgeText: AppColors.tagAmberText,
                      description: 'Owner contacts, locations, currency, branches and requests sent. Shop sales and stock stay private.',
                      onExport: () => _exportShopsCsv(shareImmediately: false),
                      onShare: () => _exportShopsCsv(shareImmediately: true),
                      buttonColor: AppColors.tagAmberText,
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                _sectionLabel('Import & history'),
                const SizedBox(height: 12),
                AdminSplit(
                  primaryFlex: 1,
                  secondaryFlex: 1,
                  breakpoint: 860,
                  primary: _importCard(),
                  secondary: _lastExportCard(),
                ),
              ],
            ),
    );
  }

  Widget _sectionLabel(String text) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 12, fontWeight: FontWeight.w700,
          color: AppColors.textSecondary, letterSpacing: 0.6,
        ),
      );

  Widget _importCard() {
    return AdminCard(
      title: 'Import External Catalog',
      subtitle: 'CSV / JSON ingestion with duplicate handling',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Bulk add FMCG products to the master catalog from a .csv or .json file, or from pasted text. '
            'Barcodes that already exist are skipped or updated, your choice.',
            style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.5),
          ),
          const SizedBox(height: 16),
          AdminButton(
            label: _canImport ? 'Open Product Importer' : 'Catalog editors only',
            icon: Icons.upload_file_rounded,
            primary: true,
            onPressed: _canImport ? _openImporter : null,
          ),
        ],
      ),
    );
  }

  Widget _lastExportCard() {
    final file = _lastExportedFile;
    return AdminCard(
      title: 'Last Export',
      subtitle: 'Files generated during this session',
      child: file == null
          ? const AdminEmptyNote(icon: Icons.history_rounded, text: 'No exports yet. Choose a format above.')
          : Row(
              children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(color: AppColors.shopBgLight, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.file_present_rounded, color: AppColors.emeraldPrimary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: AdminCellText(file.name, secondary: _lastExportedType)),
                const SizedBox(width: 12),
                AdminButton(
                  label: 'Share',
                  icon: Icons.share_rounded,
                  onPressed: () => ExportService.instance.shareFile(file),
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
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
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
          const SizedBox(height: 14),
          SizedBox(
            height: 58,
            child: Text(
              description,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isExporting ? null : onExport,
                  icon: const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: buttonColor),
                  onPressed: _isExporting ? null : onShare,
                  icon: const Icon(Icons.share_rounded, size: 18),
                  label: const Text('Share'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
