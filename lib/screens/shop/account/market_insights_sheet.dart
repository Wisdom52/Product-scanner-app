import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../config/kenya_counties.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/insights_service.dart';
import '../../../theme/app_colors.dart';

/// Lets the owner choose whether the shop contributes anonymised weekly totals
/// to StockPulse market insights, and explains exactly what that means.
class MarketInsightsSheet extends StatefulWidget {
  const MarketInsightsSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        isScrollControlled: true,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => const MarketInsightsSheet(),
      );

  @override
  State<MarketInsightsSheet> createState() => _MarketInsightsSheetState();
}

class _MarketInsightsSheetState extends State<MarketInsightsSheet> {
  final _insights = InsightsService.instance;
  String? _county;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _county = _insights.county ?? _guessCounty();
  }

  /// Pre-select the county if the shop's location names one.
  String? _guessCounty() {
    final location = (AppModeService.instance.currentMainShop?.location ?? '').toLowerCase();
    if (location.isEmpty) return null;
    for (final c in kenyaCounties) {
      if (location.contains(c.toLowerCase())) return c;
    }
    return null;
  }

  Future<void> _set(bool on) async {
    if (on && _county == null) {
      setState(() => _error = 'Choose your county first.');
      return;
    }
    if (!on) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Stop sharing?', style: TextStyle(fontWeight: FontWeight.w800)),
          content: const Text(
              'Everything this shop has sent for market insights will be deleted from StockPulse. '
              'You can turn sharing on again at any time.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep sharing')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Stop & delete', style: TextStyle(color: AppColors.error)),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await _insights.setConsent(on, county: _county);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = error;
    });
    if (error == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(on ? 'Thank you! Market insights sharing is on.' : 'Sharing stopped and your shared data deleted.'),
        backgroundColor: AppColors.tagGreenText,
      ));
    }
  }

  Future<void> _changeCounty(String? county) async {
    setState(() {
      _county = county;
      _error = null;
    });
    if (county != null && _insights.consent && county != _insights.county) {
      setState(() => _saving = true);
      final error = await _insights.setConsent(true, county: county);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _insights,
      builder: (context, _) {
        final on = _insights.consent;
        final since = _insights.consentAt;
        final lastWeek = _insights.lastSentWeek;
        return SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(color: AppColors.slateBorder, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(color: AppColors.shopBgLight, borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.insights_rounded, color: AppColors.emeraldPrimary),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Market Insights', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                          SizedBox(height: 2),
                          Text('Optional · anonymous · you can stop any time',
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Help brands understand what sells in your area. If you agree, StockPulse adds your shop\'s weekly '
                  'product totals to market reports that combine at least 10 shops, so no one can tell which shop '
                  'sold what. Your shop is never named.',
                  style: TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 16),
                _section(
                  icon: Icons.check_circle_outline_rounded,
                  color: AppColors.green,
                  title: 'What is shared (weekly totals)',
                  lines: const [
                    'Units sold and sales value per catalog product',
                    'Lowest and highest selling price, and units sold on offer',
                    'Days a product was out of stock or running low',
                    'Number of sales and the M-Pesa / cash / card / credit split',
                    'Your county (not your location or name)',
                  ],
                ),
                const SizedBox(height: 10),
                _section(
                  icon: Icons.block_rounded,
                  color: AppColors.error,
                  title: 'Never shared',
                  lines: const [
                    'Receipts, single sales or the time of day you sell',
                    'Customers, debts and expenses',
                    'Cost prices, margins or profit',
                    'Your shop name, phone number or exact location',
                  ],
                ),
                const SizedBox(height: 18),
                const Text('County', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  initialValue: _county,
                  isExpanded: true,
                  menuMaxHeight: 360,
                  hint: const Text('Choose your county'),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.map_outlined, size: 20),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  items: [for (final c in kenyaCounties) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: _saving ? null : _changeCounty,
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: on ? AppColors.greenBg : AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: on ? AppColors.green.withValues(alpha: 0.3) : AppColors.borderDefault),
                  ),
                  child: SwitchListTile(
                    value: on,
                    onChanged: _saving ? null : _set,
                    activeThumbColor: AppColors.emeraldPrimary,
                    title: Text(on ? 'Sharing is on' : 'Share anonymous market insights',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      on
                          ? [
                              if (since != null) 'Since ${DateFormat('d MMM yyyy').format(since)}',
                              lastWeek == null
                                  ? 'First week is sent after Sunday'
                                  : 'Sent up to week of ${DateFormat('d MMM').format(lastWeek)}',
                            ].join(' · ')
                          : 'Off. Nothing is sent.',
                      style: const TextStyle(fontSize: 12),
                    ),
                    secondary: _saving
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(on ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                            color: on ? AppColors.emeraldPrimary : AppColors.textMuted),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
                ],
                const SizedBox(height: 12),
                const Text(
                  'Totals are sent once a week, after the week ends, and only for products in the StockPulse catalog. '
                  'Turning sharing off deletes everything your shop has sent. Changing this needs internet.',
                  style: TextStyle(fontSize: 12, height: 1.4, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _section({required IconData icon, required Color color, required String title, required List<String> lines}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(left: 26, top: 3),
              child: Text('• $l', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            ),
        ],
      ),
    );
  }
}
