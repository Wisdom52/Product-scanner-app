import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart';
import '../config/supabase_config.dart';
import 'app_mode_service.dart';
import 'database_helper.dart';
import 'shop_auth_service.dart';

/// Market insights: an **opt-in** contribution of weekly, per-product totals
/// to StockPulse's anonymised market reports (sold to FMCG brands).
///
/// Shared, only while the owner's switch is on: for each finished week
/// (Monday to Sunday) and each catalog product, the units sold, sales value,
/// lowest and highest selling price, units sold on offer, and on how many days
/// it was out of stock or low; plus the week's order count and how much was
/// paid by M-Pesa, cash, card and credit. The shop's county is the only place
/// information.
///
/// Never shared: receipts or single sales, times of day, customers, debts,
/// expenses, cost prices, profit, the shop's own store items (loose goods with
/// store codes), or the shop's name, phone or exact location.
/// On the server, the figures are only shown to the admin portal as totals
/// across at least 10 shops (see supabase/schema.sql, "Market insights").
/// Turning the switch off deletes everything the shop has sent.
class InsightsService extends ChangeNotifier {
  static final InsightsService instance = InsightsService._();
  InsightsService._();

  static const _kConsent = 'insights_consent';
  static const _kCounty = 'insights_county';
  static const _kConsentAt = 'insights_consent_at';
  static const _kLastWeek = 'insights_last_week';
  static const _kSnapshotDay = 'insights_snapshot_day';
  static const _timeout = Duration(seconds: 20);

  /// How many finished weeks are sent at most (the server keeps 10).
  static const maxWeeksBack = 8;

  /// Version of the consent text in the Market Insights sheet. Change it
  /// whenever that text changes, so the server records which one was agreed.
  static const consentVersion = '2026-12-v1';

  /// Local stock snapshots older than this are deleted.
  static const keepSnapshotDays = 70;

  bool _loaded = false;
  bool _consent = false;
  String? _county;
  DateTime? _consentAt;
  DateTime? _lastWeek;
  bool _syncing = false;

  bool get consent => _consent;
  String? get county => _county;
  DateTime? get consentAt => _consentAt;

  /// Monday of the last week that was sent, if any.
  DateTime? get lastSentWeek => _lastWeek;

  // ── Week arithmetic (local time, weeks start on Monday) ───────────────────

  static DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Monday of the week containing [t].
  static DateTime weekStart(DateTime t) {
    final d = dayOf(t);
    return DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));
  }

  static String dayKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

  /// The finished weeks still to send, oldest first: from the week consent was
  /// given (or the week after [lastSent]) up to last week, at most
  /// [maxWeeksBack] of them.
  static List<DateTime> weeksToSend({
    required DateTime now,
    required DateTime consentAt,
    DateTime? lastSent,
  }) {
    final current = weekStart(now);
    final last = DateTime(current.year, current.month, current.day - 7);
    var first = weekStart(consentAt);
    if (lastSent != null) {
      final afterSent = DateTime(lastSent.year, lastSent.month, lastSent.day + 7);
      if (afterSent.isAfter(first)) first = afterSent;
    }
    final earliest = DateTime(current.year, current.month, current.day - 7 * maxWeeksBack);
    if (first.isBefore(earliest)) first = earliest;
    final weeks = <DateTime>[];
    for (var w = first; !w.isAfter(last); w = DateTime(w.year, w.month, w.day + 7)) {
      weeks.add(w);
    }
    return weeks;
  }

  // ── State ────────────────────────────────────────────────────────────────

  Future<void> _load() async {
    if (_loaded) return;
    final db = DatabaseHelper.instance;
    _consent = await db.getSetting(_kConsent) == '1';
    _county = await db.getSetting(_kCounty);
    _consentAt = DateTime.tryParse(await db.getSetting(_kConsentAt) ?? '');
    _lastWeek = DateTime.tryParse(await db.getSetting(_kLastWeek) ?? '');
    _loaded = true;
  }

  /// Load the saved choice (call once at start-up).
  Future<void> init() async {
    try {
      await _load();
      notifyListeners();
    } catch (e) {
      debugPrint('Insights settings not loaded: $e');
    }
  }

  /// Take the consent state from the shop's online account (sign-in, session
  /// check, or a consent change).
  Future<void> applyAccount(Map<String, dynamic> account) async {
    await _load();
    final consent = account['insights_consent'] == true;
    final county = (account['county'] as String?)?.trim();
    final at = DateTime.tryParse(account['insights_consent_at'] as String? ?? '')?.toLocal();
    final db = DatabaseHelper.instance;
    if (!consent && _consent) await _deleteSnapshots();
    if (consent && (!_consent || _consentAt != at)) {
      // New or renewed consent: start counting from the consent week again.
      _lastWeek = null;
      await db.setSetting(_kLastWeek, null);
    }
    _consent = consent;
    _county = county?.isEmpty == true ? null : county;
    _consentAt = consent ? at : null;
    await db.setSetting(_kConsent, consent ? '1' : '0');
    await db.setSetting(_kCounty, _county);
    await db.setSetting(_kConsentAt, _consentAt?.toIso8601String());
    notifyListeners();
  }

  /// Forget the choice on this phone (sign-out). The online account keeps it.
  Future<void> clearLocal() async {
    _consent = false;
    _county = null;
    _consentAt = null;
    _lastWeek = null;
    _loaded = true;
    final db = DatabaseHelper.instance;
    for (final k in [_kConsent, _kCounty, _kConsentAt, _kLastWeek]) {
      await db.setSetting(k, null);
    }
    notifyListeners();
  }

  /// Turn sharing on (with the shop's county) or off. Needs internet.
  /// Returns an error message, or null on success.
  Future<String?> setConsent(bool consent, {String? county}) async {
    final token = ShopAuthService.instance.sessionToken;
    if (token == null) return 'You are not signed in.';
    if (!SupabaseConfig.isReady) return 'The StockPulse server is not configured in this build.';
    if (consent && (county == null || county.trim().isEmpty)) return 'Choose your county.';
    try {
      final res = await SupabaseConfig.client.rpc('set_insights_consent', params: {
        'p_token': token,
        'p_consent': consent,
        'p_county': county,
        'p_consent_version': consentVersion,
      }).timeout(_timeout);
      if (res is! Map) return 'Unexpected response from the server. Please try again.';
      if (res['success'] != true) {
        if (res['signed_out'] == true) {
          await ShopAuthService.instance.handleSessionEnded(res['error'] as String?);
        }
        return res['error'] as String? ?? 'Could not save your choice.';
      }
      if (res['shop'] is Map) await applyAccount(Map<String, dynamic>.from(res['shop'] as Map));
      if (consent) unawaited(sync());
      return null;
    } catch (e) {
      debugPrint('Insights consent change failed: $e');
      return 'Couldn\'t reach StockPulse. Check your internet connection and try again.';
    }
  }

  // ── Collection and upload ────────────────────────────────────────────────

  static Future<void> ensureTable(DatabaseExecutor db) => db.execute('''
        CREATE TABLE IF NOT EXISTS insight_stock_days (
          day TEXT NOT NULL,
          shop_id INTEGER NOT NULL,
          barcode TEXT NOT NULL,
          is_out INTEGER NOT NULL,
          is_low INTEGER NOT NULL,
          PRIMARY KEY (day, shop_id, barcode)
        )
      ''');

  Future<void> _deleteSnapshots() async {
    final db = await DatabaseHelper.instance.database;
    await ensureTable(db);
    await db.delete('insight_stock_days');
    await DatabaseHelper.instance.setSetting(_kSnapshotDay, null);
  }

  /// The signed-in shop and its branches (their figures are sent together).
  Future<List<int>> _shopIds() async {
    final main = AppModeService.instance.currentMainShop;
    if (main?.id == null) return [];
    final branches = await DatabaseHelper.instance.getBranches(main!.id!);
    return [main.id!, ...branches.map((b) => b.id).whereType<int>()];
  }

  /// Record today's out-of-stock / low-stock state of each product, once a
  /// day, while sharing is on.
  Future<void> _snapshotToday(Database db, List<int> shopIds) async {
    final today = dayKey(DateTime.now());
    if (await DatabaseHelper.instance.getSetting(_kSnapshotDay) == today) return;
    final marks = List.filled(shopIds.length, '?').join(',');
    await db.transaction((txn) async {
      await txn.rawInsert('''
        INSERT OR REPLACE INTO insight_stock_days (day, shop_id, barcode, is_out, is_low)
        SELECT ?, shop_id, barcode,
               CASE WHEN stock_quantity <= 0 THEN 1 ELSE 0 END,
               CASE WHEN stock_quantity > 0 AND stock_quantity <= COALESCE(low_stock_threshold, 5) THEN 1 ELSE 0 END
          FROM shop_inventory
         WHERE shop_id IN ($marks)
           AND barcode NOT IN (SELECT barcode FROM products WHERE store_shop_id IS NOT NULL)
      ''', [today, ...shopIds]);
      final cutoff = dayKey(DateTime.now().subtract(const Duration(days: keepSnapshotDays)));
      await txn.delete('insight_stock_days', where: 'day < ?', whereArgs: [cutoff]);
    });
    await DatabaseHelper.instance.setSetting(_kSnapshotDay, today);
  }

  /// One week's figures for [shopIds]: the summary and the per-product rows.
  @visibleForTesting
  static Future<({Map<String, num> summary, List<Map<String, Object?>> items})> weekFigures(
    DatabaseExecutor db,
    List<int> shopIds,
    DateTime week,
  ) async {
    final start = week;
    final end = DateTime(week.year, week.month, week.day + 7);
    final marks = List.filled(shopIds.length, '?').join(',');
    final range = [...shopIds, start.toIso8601String(), end.toIso8601String()];

    final sum = (await db.rawQuery('''
      SELECT COUNT(*) AS orders,
             COALESCE(SUM(total_amount), 0.0) AS revenue,
             COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%mpesa%'
                                 OR lower(payment_method) LIKE '%m-pesa%' THEN total_amount END), 0.0) AS mpesa,
             COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%cash%' THEN total_amount END), 0.0) AS cash,
             COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%card%' THEN total_amount END), 0.0) AS card,
             COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%credit%' THEN total_amount END), 0.0) AS credit
        FROM sales
       WHERE shop_id IN ($marks) AND created_at >= ? AND created_at < ?
    ''', range)).first;

    final sold = await db.rawQuery('''
      SELECT si.barcode AS barcode,
             SUM(si.quantity) AS units,
             SUM(si.subtotal) AS revenue,
             MIN(si.unit_price) AS min_price,
             MAX(si.unit_price) AS max_price,
             SUM(CASE WHEN inv.selling_price IS NOT NULL AND si.unit_price < inv.selling_price - 0.005
                      THEN si.quantity ELSE 0 END) AS promo_units
        FROM sale_items si
        JOIN sales s ON s.id = si.sale_id
        LEFT JOIN shop_inventory inv ON inv.shop_id = s.shop_id AND inv.barcode = si.barcode
       WHERE s.shop_id IN ($marks) AND s.created_at >= ? AND s.created_at < ?
         AND si.barcode NOT IN (SELECT barcode FROM products WHERE store_shop_id IS NOT NULL)
       GROUP BY si.barcode
    ''', range);

    final stock = await db.rawQuery('''
      SELECT barcode,
             COUNT(DISTINCT day) AS days_observed,
             COUNT(DISTINCT CASE WHEN is_out = 1 THEN day END) AS days_out,
             COUNT(DISTINCT CASE WHEN is_low = 1 THEN day END) AS days_low
        FROM insight_stock_days
       WHERE shop_id IN ($marks) AND day >= ? AND day < ?
         AND barcode NOT IN (SELECT barcode FROM products WHERE store_shop_id IS NOT NULL)
       GROUP BY barcode
    ''', [...shopIds, dayKey(start), dayKey(end)]);

    final items = <String, Map<String, Object?>>{};
    var units = 0;
    for (final r in sold) {
      final barcode = (r['barcode'] as String?)?.trim() ?? '';
      if (barcode.isEmpty) continue;
      units += (r['units'] as num?)?.toInt() ?? 0;
      items[barcode] = {
        'barcode': barcode,
        'units': r['units'] ?? 0,
        'revenue': r['revenue'] ?? 0,
        'min_price': r['min_price'],
        'max_price': r['max_price'],
        'promo_units': r['promo_units'] ?? 0,
        'days_observed': 0,
        'days_out': 0,
        'days_low': 0,
      };
    }
    for (final r in stock) {
      final barcode = (r['barcode'] as String?)?.trim() ?? '';
      if (barcode.isEmpty) continue;
      final item = items.putIfAbsent(barcode, () => {
            'barcode': barcode,
            'units': 0,
            'revenue': 0,
            'min_price': null,
            'max_price': null,
            'promo_units': 0,
          });
      item['days_observed'] = r['days_observed'] ?? 0;
      item['days_out'] = r['days_out'] ?? 0;
      item['days_low'] = r['days_low'] ?? 0;
    }

    return (
      summary: <String, num>{
        'orders': (sum['orders'] as num?) ?? 0,
        'units': units,
        'revenue': (sum['revenue'] as num?) ?? 0,
        'mpesa': (sum['mpesa'] as num?) ?? 0,
        'cash': (sum['cash'] as num?) ?? 0,
        'card': (sum['card'] as num?) ?? 0,
        'credit': (sum['credit'] as num?) ?? 0,
      },
      items: items.values.toList(),
    );
  }

  /// Take today's stock snapshot and send any finished weeks not yet sent.
  /// Does nothing unless sharing is on and the shop is signed in.
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    try {
      await _load();
      final token = ShopAuthService.instance.sessionToken;
      if (!_consent || _consentAt == null || token == null) return;
      final shopIds = await _shopIds();
      if (shopIds.isEmpty) return;
      final db = await DatabaseHelper.instance.database;
      await ensureTable(db);
      await _snapshotToday(db, shopIds);

      if (!SupabaseConfig.isReady) return;
      final weeks = weeksToSend(now: DateTime.now(), consentAt: _consentAt!, lastSent: _lastWeek);
      for (final week in weeks) {
        final figures = await weekFigures(db, shopIds, week);
        final res = await SupabaseConfig.client.rpc('submit_insights', params: {
          'p_token': token,
          'p_week': dayKey(week),
          'p_summary': figures.summary,
          'p_items': figures.items,
        }).timeout(_timeout);
        if (res is! Map || res['success'] != true) {
          if (res is Map && res['signed_out'] == true) {
            await ShopAuthService.instance.handleSessionEnded(res['error'] as String?);
          } else if (res is Map && res['no_consent'] == true) {
            // Turned off from another phone.
            await applyAccount({'insights_consent': false, 'county': _county});
          } else {
            debugPrint('Insights week ${dayKey(week)} not accepted: ${res is Map ? res['error'] : res}');
          }
          return; // try again at the next sync
        }
        _lastWeek = week;
        await DatabaseHelper.instance.setSetting(_kLastWeek, dayKey(week));
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Insights sync skipped: $e');
    } finally {
      _syncing = false;
    }
  }
}
