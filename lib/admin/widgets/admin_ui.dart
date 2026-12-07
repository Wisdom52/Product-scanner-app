import 'dart:async';
import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import '../services/admin_auth_service.dart';
import '../services/catalog_service.dart';

/// Shared building blocks for the Administrator web portal.
///
/// The portal is used mostly on laptops and desktops, so every screen has a
/// desktop layout (sidebar shell, page header, cards and data tables). Below
/// [AdminBreakpoints.compact] the screens fall back to their phone layout.

// ── Breakpoints ─────────────────────────────────────────────────────────────

class AdminBreakpoints {
  /// Below this width the portal uses the phone layout (bottom navigation).
  static const double compact = 760;

  /// At or above this width the sidebar shows labels; between [compact] and
  /// this it collapses to an icon rail.
  static const double expanded = 1200;

  /// Maximum width of page content on very large monitors.
  static const double maxContentWidth = 1440;

  static bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < compact;
}

// ── Live product-requests feed ──────────────────────────────────────────────

/// One shared real-time subscription to `product_requests`, owned by the
/// shell and read by the sidebar badge, the dashboard and the requests page.
class RequestsFeed extends ChangeNotifier {
  StreamSubscription<List<Map<String, dynamic>>>? _sub;
  List<Map<String, dynamic>>? _data;
  Object? _error;

  List<Map<String, dynamic>>? get data => _data;
  Object? get error => _error;
  bool get isLoading => _data == null && _error == null;

  List<Map<String, dynamic>> withStatus(String status) =>
      (_data ?? const []).where((r) => r['status'] == status).toList();

  int get pendingCount => withStatus('pending').length;

  void start() {
    if (_sub != null) return;
    final Stream<List<Map<String, dynamic>>> stream;
    try {
      stream = CatalogService.instance.watchRequests();
    } catch (e) {
      _error = e;
      return;
    }
    _sub = stream.listen(
      (rows) {
        _data = rows;
        _error = null;
        notifyListeners();
      },
      onError: (Object e) {
        _error = e;
        notifyListeners();
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

// ── Sign out ────────────────────────────────────────────────────────────────

Future<void> confirmAdminSignOut(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Sign out?'),
      content: const Text('You will return to the portal login screen.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
          child: const Text('Sign Out'),
        ),
      ],
    ),
  );
  if (ok == true) AdminAuthService.instance.signOut();
}

// ── Adaptive modal ──────────────────────────────────────────────────────────

/// Bottom sheet on phones, centered dialog on larger screens.
Future<T?> showAdminModal<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double maxWidth = 540,
}) {
  if (AdminBreakpoints.isCompact(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: builder,
    );
  }
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(32),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxWidth,
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.9,
        ),
        child: builder(ctx),
      ),
    ),
  );
}

// ── Page scaffold ───────────────────────────────────────────────────────────

/// A portal page: a header with the title and actions, then the content.
///
/// On desktop the header is a white bar and the content sits on the grey
/// canvas, capped at [AdminBreakpoints.maxContentWidth]. On phones it is a
/// regular [AppBar] page.
class AdminPage extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Header actions on desktop (usually [AdminButton]s).
  final List<Widget> actions;

  /// App bar actions on phones (usually [IconButton]s).
  final List<Widget> compactActions;

  /// Phone-only floating action button.
  final Widget? floatingActionButton;

  /// When true, [body] is placed in a scroll view. When false, [body] fills
  /// the remaining height (use for pages with their own scrolling table).
  final bool scrollable;
  final Future<void> Function()? onRefresh;

  /// Shows a back button (for pages pushed as a route).
  final bool showBack;

  final Widget body;

  const AdminPage({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
    this.compactActions = const [],
    this.floatingActionButton,
    this.scrollable = true,
    this.onRefresh,
    this.showBack = false,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    return compact ? _buildCompact(context) : _buildDesktop(context);
  }

  Widget _buildCompact(BuildContext context) {
    Widget content = body;
    if (scrollable) {
      content = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: body,
      );
    }
    if (onRefresh != null && scrollable) {
      content = RefreshIndicator(color: AppColors.emeraldPrimary, onRefresh: onRefresh!, child: content);
    }
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: showBack,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
            if (subtitle != null)
              Text(subtitle!, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
          ],
        ),
        actions: [...compactActions, const SizedBox(width: 8)],
      ),
      floatingActionButton: floatingActionButton,
      body: content,
    );
  }

  Widget _buildDesktop(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final hPad = width >= 1400 ? 40.0 : 28.0;

    Widget content = scrollable
        ? SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, 28, hPad, 40),
            child: _constrained(body),
          )
        : Padding(
            padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 24),
            child: _constrained(body),
          );

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: AppColors.borderDefault)),
            ),
            padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 18),
            child: _constrained(
              Row(
                children: [
                  if (showBack) ...[
                    IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary, letterSpacing: -0.4,
                          ),
                        ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle!, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                        ],
                      ],
                    ),
                  ),
                  for (var i = 0; i < actions.length; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    actions[i],
                  ],
                ],
              ),
            ),
          ),
          Expanded(child: content),
        ],
      ),
    );
  }

  Widget _constrained(Widget child) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AdminBreakpoints.maxContentWidth),
          child: child,
        ),
      );
}

// ── Buttons ─────────────────────────────────────────────────────────────────

/// Compact desktop button used in page headers and toolbars.
class AdminButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final Color? color;

  const AdminButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 14);
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const textStyle = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
    final iconWidget = icon == null ? null : Icon(icon, size: 18);

    if (primary) {
      final style = ElevatedButton.styleFrom(
        backgroundColor: color ?? AppColors.emeraldPrimary,
        foregroundColor: Colors.white,
        padding: padding,
        shape: shape,
        textStyle: textStyle,
      );
      return iconWidget == null
          ? ElevatedButton(style: style, onPressed: onPressed, child: Text(label))
          : ElevatedButton.icon(style: style, onPressed: onPressed, icon: iconWidget, label: Text(label));
    }
    final style = OutlinedButton.styleFrom(
      foregroundColor: color ?? AppColors.textPrimary,
      side: BorderSide(color: color?.withValues(alpha: 0.35) ?? AppColors.borderMedium),
      padding: padding,
      shape: shape,
      textStyle: textStyle,
    );
    return iconWidget == null
        ? OutlinedButton(style: style, onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(style: style, onPressed: onPressed, icon: iconWidget, label: Text(label));
  }
}

// ── Cards ───────────────────────────────────────────────────────────────────

/// White surface with an optional titled header.
class AdminCard extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AdminCard({
    super.key,
    this.title,
    this.subtitle,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(20),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderDefault),
        boxShadow: const [
          BoxShadow(color: Color.fromRGBO(15, 23, 42, 0.03), blurRadius: 12, offset: Offset(0, 4)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title!,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(subtitle!, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) trailing!,
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.borderDefault),
          ],
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Headline metric tile.
class KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? footnote;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  /// Smaller padding and type for phone layouts.
  final bool dense;

  const KpiCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    this.footnote,
    this.onTap,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderDefault),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        hoverColor: color.withValues(alpha: 0.03),
        child: Padding(
          padding: EdgeInsets.all(dense ? 14 : 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                    SizedBox(height: dense ? 6 : 8),
                    Text(value,
                        style: TextStyle(
                          fontSize: dense ? 22 : 28, fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary, letterSpacing: -0.8, height: 1.1,
                        )),
                    if (footnote != null) ...[
                      const SizedBox(height: 6),
                      Text(footnote!,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: dense ? 32 : 42, height: dense ? 32 : 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(dense ? 8 : 10),
                ),
                child: Icon(icon, color: color, size: dense ? 17 : 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Responsive grid of equal-width tiles (KPI rows, card grids).
class AdminGrid extends StatelessWidget {
  final List<Widget> children;

  /// Minimum width of one tile; the column count follows from it.
  final double minTileWidth;
  final int maxColumns;
  final double spacing;

  const AdminGrid({
    super.key,
    required this.children,
    this.minTileWidth = 240,
    this.maxColumns = 4,
    this.spacing = 16,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final cols = ((constraints.maxWidth + spacing) / (minTileWidth + spacing))
          .floor()
          .clamp(1, maxColumns);
      final tileWidth = (constraints.maxWidth - spacing * (cols - 1)) / cols;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final c in children) SizedBox(width: tileWidth, child: c)],
      );
    });
  }
}

/// Two panes side by side on wide content, stacked on narrow content.
class AdminSplit extends StatelessWidget {
  final Widget primary;
  final Widget secondary;
  final int primaryFlex;
  final int secondaryFlex;
  final double breakpoint;

  /// Stretch both panes to the taller one's height (side-by-side only).
  /// Do not use with panes that contain a [LayoutBuilder].
  final bool equalHeight;

  const AdminSplit({
    super.key,
    required this.primary,
    required this.secondary,
    this.primaryFlex = 3,
    this.secondaryFlex = 2,
    this.breakpoint = 980,
    this.equalHeight = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth < breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [primary, const SizedBox(height: 16), secondary],
        );
      }
      final row = Row(
        crossAxisAlignment: equalHeight ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
        children: [
          Expanded(flex: primaryFlex, child: primary),
          const SizedBox(width: 16),
          Expanded(flex: secondaryFlex, child: secondary),
        ],
      );
      return equalHeight ? IntrinsicHeight(child: row) : row;
    });
  }
}

// ── Badges ──────────────────────────────────────────────────────────────────

class AdminBadge extends StatelessWidget {
  final String text;
  final Color color;
  final Color background;
  final IconData? icon;

  const AdminBadge({
    super.key,
    required this.text,
    required this.color,
    required this.background,
    this.icon,
  });

  const AdminBadge.neutral(this.text, {super.key, this.icon})
      : color = AppColors.textSecondary,
        background = AppColors.surfaceContainerHigh;

  const AdminBadge.category(this.text, {super.key, this.icon})
      : color = AppColors.emeraldPrimary,
        background = AppColors.shopBgLight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Data table ──────────────────────────────────────────────────────────────

class AdminColumn {
  final String label;
  final int flex;

  /// Fixed width instead of [flex].
  final double? width;
  final bool alignEnd;

  const AdminColumn(this.label, {this.flex = 1, this.width, this.alignEnd = false});
}

/// Lightweight data table with a sticky header, hover rows and row taps.
///
/// With [expand] it fills the available height and scrolls its rows (use
/// inside an [Expanded]); otherwise it sizes to its rows.
class AdminTable extends StatelessWidget {
  final List<AdminColumn> columns;
  final int rowCount;
  final List<Widget> Function(int index) cells;
  final void Function(int index)? onRowTap;
  final bool expand;
  final Widget? empty;

  /// Draws the outer rounded border (off when placed inside an [AdminCard]).
  final bool bordered;

  /// Widgets that replace the label of the header cell at a column index
  /// (e.g. a select-all checkbox).
  final Map<int, Widget> headerCells;

  const AdminTable({
    super.key,
    required this.columns,
    required this.rowCount,
    required this.cells,
    this.onRowTap,
    this.expand = false,
    this.empty,
    this.bordered = true,
    this.headerCells = const {},
  });

  Widget _row(List<Widget> children, {bool header = false}) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20, vertical: header ? 12 : 14),
      child: Row(
        children: [
          for (var i = 0; i < columns.length; i++) ...[
            if (i > 0) const SizedBox(width: 16),
            _cell(columns[i], children[i]),
          ],
        ],
      ),
    );
  }

  Widget _cell(AdminColumn col, Widget child) {
    final aligned = Align(
      alignment: col.alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: child,
    );
    return col.width != null
        ? SizedBox(width: col.width, child: aligned)
        : Expanded(flex: col.flex, child: aligned);
  }

  Widget _buildRow(int i) {
    return Material(
      color: Colors.white,
      child: InkWell(
        onTap: onRowTap == null ? null : () => onRowTap!(i),
        hoverColor: AppColors.surfaceContainerLow,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
          ),
          child: _row(cells(i)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final header = Container(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: AppColors.borderDefault)),
      ),
      child: _row(
        [
          for (var i = 0; i < columns.length; i++)
            headerCells[i] ??
                Text(
                  columns[i].label.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w700,
                    color: AppColors.textMuted, letterSpacing: 0.6,
                  ),
                ),
        ],
        header: true,
      ),
    );

    final Widget rows;
    if (rowCount == 0 && empty != null) {
      rows = expand ? Expanded(child: empty!) : empty!;
    } else if (expand) {
      rows = Expanded(
        child: ListView.builder(itemCount: rowCount, itemBuilder: (_, i) => _buildRow(i)),
      );
    } else {
      rows = Column(children: [for (var i = 0; i < rowCount; i++) _buildRow(i)]);
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: bordered ? BorderRadius.circular(14) : null,
      ),
      foregroundDecoration: bordered
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderDefault),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [header, rows],
      ),
    );
  }
}

/// Two-line table cell: bold primary text with muted secondary text.
class AdminCellText extends StatelessWidget {
  final String primary;
  final String? secondary;
  final bool mono;

  const AdminCellText(this.primary, {super.key, this.secondary, this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          primary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: secondary != null ? FontWeight.w700 : FontWeight.w500,
            color: AppColors.textPrimary,
            fontFamily: mono ? 'monospace' : null,
          ),
        ),
        if (secondary != null && secondary!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            secondary!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ],
    );
  }
}

/// Muted placeholder used inside cards when there is nothing to show.
class AdminEmptyNote extends StatelessWidget {
  final IconData icon;
  final String text;
  const AdminEmptyNote({super.key, required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 28, color: AppColors.textMuted),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
