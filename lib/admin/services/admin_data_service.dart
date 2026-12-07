import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import 'catalog_service.dart' show AuditEntry;

/// Account status of a shop, set by support staff.
enum ShopStatus {
  unverified('unverified', 'Unverified'),
  verified('verified', 'Verified'),
  suspended('suspended', 'Suspended'),
  deactivated('deactivated', 'Deactivated');

  final String value;
  final String label;
  const ShopStatus(this.value, this.label);

  static ShopStatus fromValue(String? v) =>
      ShopStatus.values.firstWhere((s) => s.value == v, orElse: () => ShopStatus.unverified);
}

const shopPlans = {'free': 'Free', 'standard': 'Standard', 'premium': 'Premium'};
const billingStatuses = {
  'none': 'No billing',
  'trial': 'Trial',
  'active': 'Paid',
  'overdue': 'Overdue',
  'cancelled': 'Cancelled',
};

/// A shop from the directory plus privacy-safe usage numbers.
class ShopAccount {
  final Map<String, dynamic> raw;
  ShopAccount(this.raw);

  String get id => raw['id'] as String;
  String get name => raw['name'] as String? ?? '';
  String get ownerName => raw['owner_name'] as String? ?? '';
  String get phone => (raw['phone'] as String? ?? '').trim();
  String get location => (raw['location'] as String? ?? '').trim();
  String get currency => raw['currency'] as String? ?? '';
  int get branchCount => (raw['branch_count'] as num?)?.toInt() ?? 0;
  List<String> get branchNames => [for (final b in (raw['branch_names'] as List? ?? const [])) '$b'];
  ShopStatus get status => ShopStatus.fromValue(raw['status'] as String?);
  String get statusReason => raw['status_reason'] as String? ?? '';
  String get plan => raw['plan'] as String? ?? 'free';
  String get billingStatus => raw['billing_status'] as String? ?? 'none';
  DateTime? get paidUntil => _date(raw['paid_until']);
  String get appVersion => raw['app_version'] as String? ?? '';
  DateTime? get registeredAt => _date(raw['registered_at']);
  DateTime? get lastSeenAt => _date(raw['last_seen_at']);
  DateTime? get verifiedAt => _date(raw['verified_at']);
  int get requestsTotal => (raw['requests_total'] as num?)?.toInt() ?? 0;
  int get requestsPending => (raw['requests_pending'] as num?)?.toInt() ?? 0;
  int get requestsApproved => (raw['requests_approved'] as num?)?.toInt() ?? 0;
  int get requestsRejected => (raw['requests_rejected'] as num?)?.toInt() ?? 0;
  int get lookups30d => (raw['lookups_30d'] as num?)?.toInt() ?? 0;
  int get lookupHits30d => (raw['lookup_hits_30d'] as num?)?.toInt() ?? 0;
  int get notesCount => (raw['notes_count'] as num?)?.toInt() ?? 0;

  /// Number the owner logs in with (2547XXXXXXXX), if set.
  String get loginPhone => (raw['phone_normalized'] as String? ?? '').trim();

  /// Whether the shop has a login password (older shops may not).
  bool get hasPassword => raw['has_password'] == true;

  /// Share of this shop's online lookups that the catalog answered.
  double? get coverage30d => lookups30d == 0 ? null : lookupHits30d / lookups30d;

  /// Days since the phone last synced.
  int? get daysSinceSeen => lastSeenAt == null ? null : DateTime.now().difference(lastSeenAt!).inDays;

  bool get isPaymentLate =>
      billingStatus == 'overdue' ||
      (billingStatus == 'active' && paidUntil != null && paidUntil!.isBefore(DateTime.now()));

  static DateTime? _date(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
}

class ShopNote {
  final int id;
  final String authorId;
  final String authorEmail;
  final String body;
  final DateTime createdAt;

  const ShopNote(this.id, this.authorId, this.authorEmail, this.body, this.createdAt);

  factory ShopNote.fromMap(Map<String, dynamic> m) => ShopNote(
        m['id'] as int,
        m['author_id'] as String? ?? '',
        m['author_email'] as String? ?? '',
        m['body'] as String? ?? '',
        DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

class AdminMember {
  final String userId;
  final String email;
  final String role;
  final DateTime? createdAt;
  final DateTime? lastSignInAt;
  final bool mfaEnabled;

  const AdminMember(this.userId, this.email, this.role, this.createdAt, this.lastSignInAt, this.mfaEnabled);

  factory AdminMember.fromMap(Map<String, dynamic> m) => AdminMember(
        m['user_id'] as String,
        m['email'] as String? ?? '',
        m['role'] as String? ?? 'viewer',
        DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal(),
        DateTime.tryParse(m['last_sign_in_at'] as String? ?? '')?.toLocal(),
        m['mfa_enabled'] as bool? ?? false,
      );
}

class AdminInvite {
  final String email;
  final String role;
  final DateTime createdAt;
  const AdminInvite(this.email, this.role, this.createdAt);
}

/// Shop accounts, the admin team, the audit log and reports.
class AdminDataService {
  static final AdminDataService instance = AdminDataService._();
  AdminDataService._();

  SupabaseClient get _db => SupabaseConfig.client;

  // ── Shop accounts ─────────────────────────────────────────────────────────

  Future<List<ShopAccount>> shopOverview() async {
    final res = await _db.rpc('admin_shop_overview');
    return [for (final m in (res as List? ?? const [])) ShopAccount((m as Map).cast<String, dynamic>())];
  }

  /// Change status / plan / billing. Null arguments keep the current value.
  Future<void> setShopAccount(
    String shopId, {
    ShopStatus? status,
    String? statusReason,
    String? plan,
    String? billingStatus,
    DateTime? paidUntil,
    bool clearPaidUntil = false,
  }) async {
    await _db.rpc('set_shop_account', params: {
      'p_id': shopId,
      'p_status': status?.value,
      'p_status_reason': statusReason,
      'p_plan': plan,
      'p_billing_status': billingStatus,
      'p_paid_until': paidUntil == null
          ? null
          : '${paidUntil.year.toString().padLeft(4, '0')}-${paidUntil.month.toString().padLeft(2, '0')}-${paidUntil.day.toString().padLeft(2, '0')}',
      'p_clear_paid_until': clearPaidUntil,
    });
  }

  /// Set a temporary login password (and optionally the login phone number)
  /// for a shop whose owner forgot it. Signs the shop out everywhere; the
  /// owner must choose a new password at the next sign-in. [reason] (how the
  /// owner's identity was confirmed) is kept in the audit log.
  Future<void> resetShopLogin(String shopId,
      {required String temporaryPassword, String? phone, required String reason}) async {
    await _db.rpc('admin_reset_shop_login', params: {
      'p_id': shopId,
      'p_new_password': temporaryPassword,
      'p_phone': (phone == null || phone.trim().isEmpty) ? null : phone.trim(),
      'p_reason': reason.trim(),
    });
  }

  Future<List<ShopNote>> shopNotes(String shopId) async {
    final rows = await _db.from('shop_notes').select().eq('shop_id', shopId).order('created_at', ascending: false);
    return rows.map(ShopNote.fromMap).toList();
  }

  Future<void> addShopNote(String shopId, String body) async {
    await _db.from('shop_notes').insert({'shop_id': shopId, 'body': body.trim()});
  }

  Future<void> deleteShopNote(int id) async {
    await _db.from('shop_notes').delete().eq('id', id);
  }

  /// Audit entries about one shop (status changes, plan changes, notes).
  Future<List<AuditEntry>> shopHistory(String shopId) async {
    final rows = await _db
        .from('audit_log')
        .select()
        .eq('entity_type', 'shop')
        .eq('entity_id', shopId)
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map(AuditEntry.fromMap).toList();
  }

  // ── Team ──────────────────────────────────────────────────────────────────

  Future<List<AdminMember>> listAdmins() async {
    final res = await _db.rpc('list_admins');
    return [for (final m in (res as List? ?? const [])) AdminMember.fromMap((m as Map).cast<String, dynamic>())];
  }

  Future<List<AdminInvite>> listInvites() async {
    final rows = await _db.from('admin_invites').select().order('created_at', ascending: false);
    return [
      for (final r in rows)
        AdminInvite(
          r['email'] as String,
          r['role'] as String,
          DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        ),
    ];
  }

  Future<void> inviteAdmin(String email, String role) async {
    await _db.rpc('invite_admin', params: {'p_email': email, 'p_role': role});
  }

  Future<void> revokeInvite(String email) async {
    await _db.from('admin_invites').delete().eq('email', email);
  }

  Future<void> setAdminRole(String userId, String role) async {
    await _db.rpc('set_admin_role', params: {'p_user_id': userId, 'p_role': role});
  }

  Future<void> removeAdmin(String userId) async {
    await _db.rpc('remove_admin', params: {'p_user_id': userId});
  }

  // ── Audit log ─────────────────────────────────────────────────────────────

  /// Newest first. [before] pages backwards by id.
  Future<List<AuditEntry>> auditLog({
    String? entityType,
    String? search,
    DateTime? since,
    int? before,
    int limit = 100,
  }) async {
    var q = _db.from('audit_log').select();
    if (entityType != null && entityType.isNotEmpty) q = q.eq('entity_type', entityType);
    if (since != null) q = q.gte('created_at', since.toUtc().toIso8601String());
    if (before != null) q = q.lt('id', before);
    if (search != null && search.trim().isNotEmpty) {
      final term = search.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ');
      q = q.or('actor_email.ilike.%$term%,summary.ilike.%$term%,action.ilike.%$term%,entity_id.ilike.%$term%');
    }
    final rows = await q.order('id', ascending: false).limit(limit);
    return rows.map(AuditEntry.fromMap).toList();
  }

  // ── Reports ───────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>> report({int days = 30}) async {
    final res = await _db.rpc('admin_report', params: {'p_days': days});
    return (res as Map).cast<String, dynamic>();
  }

  // ── Market insights ───────────────────────────────────────────────────────

  /// Anonymised market totals from consenting shops (see admin_insights in
  /// supabase/schema.sql: only groups of 10+ shops are returned).
  Future<Map<String, dynamic>> insights({int weeks = 4, String? county}) async {
    final res = await _db.rpc('admin_insights', params: {'p_weeks': weeks, 'p_county': county});
    return (res as Map).cast<String, dynamic>();
  }
}
