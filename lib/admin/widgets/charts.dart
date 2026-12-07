import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

/// Chart colors, validated with the dataviz palette checker on the white
/// surface (lightness band, chroma, colour-blind separation and 3:1 contrast
/// all pass). Text never uses these — only marks do.
class ChartColors {
  static const series1 = Color(0xFF0D9488); // teal  — "found", single series
  static const series2 = Color(0xFFE2622A); // orange — "missed"
  static const grid = Color(0xFFEDF1F5);
  static const axisText = AppColors.textMuted;
}

/// Legend: colored swatch + name in text ink.
class ChartLegend extends StatelessWidget {
  final List<(String, Color)> items;
  const ChartLegend(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final (label, color) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 6),
              Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          ),
      ],
    );
  }
}

/// One column of a bar chart: stacked segments from the baseline up.
class BarDatum {
  final String label; // x-axis label (may be shown sparsely)
  final List<double> values; // one per series, bottom first
  final String tooltip;
  const BarDatum(this.label, this.values, this.tooltip);

  double get total => values.fold(0, (a, b) => a + b);
}

/// Vertical (optionally stacked) column chart with a recessive grid,
/// ≤ 24px columns, 4px rounded tops, a 2px gap between stacked segments
/// and a hover tooltip on the whole column.
class ColumnChart extends StatelessWidget {
  final List<BarDatum> data;
  final List<Color> colors;
  final double height;

  /// Show every n-th x label (auto when null).
  final int? labelEvery;

  const ColumnChart({super.key, required this.data, required this.colors, this.height = 200, this.labelEvery});

  static double niceMax(double v) {
    if (v <= 0) return 1;
    final exp = math.pow(10, (math.log(v) / math.ln10).floor()).toDouble();
    for (final m in const [1, 2, 2.5, 5, 10]) {
      if (v <= m * exp) return m * exp;
    }
    return 10 * exp;
  }

  static String fmt(double v) =>
      v >= 1000 ? '${(v / 1000).toStringAsFixed(v >= 10000 ? 0 : 1)}k' : v.round().toString();

  @override
  Widget build(BuildContext context) {
    final maxV = niceMax(data.fold<double>(0, (m, d) => math.max(m, d.total)));
    const ticks = 4;
    const axisW = 36.0;
    const labelH = 20.0;
    final every = labelEvery ?? math.max(1, (data.length / 7).ceil());

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: height + labelH,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // y-axis labels
            SizedBox(
              width: axisW,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var t = 0; t <= ticks; t++)
                    Positioned(
                      right: 6,
                      top: height - height * t / ticks - 7,
                      child: Text(fmt(maxV * t / ticks),
                          style: const TextStyle(fontSize: 10.5, color: ChartColors.axisText)),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    height: height,
                    child: Stack(
                      children: [
                        // gridlines
                        for (var t = 0; t <= ticks; t++)
                          Positioned(
                            left: 0,
                            right: 0,
                            top: height - height * t / ticks - (t == 0 ? 1 : 0.5),
                            child: Container(
                                height: t == 0 ? 1 : 1, color: t == 0 ? AppColors.borderDefault : ChartColors.grid),
                          ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [for (final d in data) Expanded(child: _column(d, maxV))],
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: labelH,
                    child: Row(
                      children: [
                        for (var i = 0; i < data.length; i++)
                          Expanded(
                            child: OverflowBox(
                              maxWidth: 80,
                              // Every n-th label plus the last, skipping one that would crowd the last.
                              child: i == data.length - 1 || (i % every == 0 && data.length - 1 - i >= every * 0.75)
                                  ? Padding(
                                      padding: const EdgeInsets.only(top: 5),
                                      child: Text(data[i].label,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(fontSize: 10.5, color: ChartColors.axisText)),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                      ],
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

  Widget _column(BarDatum d, double maxV) {
    // Segment heights, with a 2px surface gap between stacked segments.
    final segments = <Widget>[];
    final nonZero = [
      for (var s = 0; s < d.values.length; s++)
        if (d.values[s] > 0) s
    ];
    for (var k = nonZero.length - 1; k >= 0; k--) {
      final s = nonZero[k];
      final isTop = k == nonZero.length - 1;
      final h = math.max(2.0, height * d.values[s] / maxV - (k > 0 ? 2 : 0));
      segments.add(Container(
        height: h,
        decoration: BoxDecoration(
          color: colors[s % colors.length],
          borderRadius: isTop ? const BorderRadius.vertical(top: Radius.circular(4)) : null,
        ),
      ));
      if (k > 0) segments.add(const SizedBox(height: 2));
    }
    return Tooltip(
      message: d.tooltip,
      waitDuration: Duration.zero,
      child: Container(
        // Hit target is the full column, larger than the mark.
        height: height,
        color: Colors.transparent,
        alignment: Alignment.bottomCenter,
        child: LayoutBuilder(
          builder: (context, c) => SizedBox(
            width: math.min(24, math.max(2, c.maxWidth - 3)),
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: segments),
          ),
        ),
      ),
    );
  }
}

/// Ranked horizontal bars (label · bar · value), for short category lists.
class RankedBars extends StatelessWidget {
  final List<(String, double)> rows;
  final Color color;
  final String Function(double)? format;

  const RankedBars({super.key, required this.rows, this.color = ChartColors.series1, this.format});

  @override
  Widget build(BuildContext context) {
    final maxV = rows.fold<double>(0, (m, r) => math.max(m, r.$2));
    return Column(
      children: [
        for (final (label, v) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 110,
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) => Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: maxV == 0 ? 0 : math.max(3, c.maxWidth * v / maxV),
                        height: 12,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 52,
                  child: Text(format?.call(v) ?? v.round().toString(),
                      textAlign: TextAlign.right,
                      style:
                          const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.textPrimary)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
