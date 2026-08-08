import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/app_theme.dart';
import '../../../../core/utils/helpers.dart';

/// Charts for `GET /db/dashboard/trends`.
///
/// Two questions, two forms:
///
/// * **How much, and when** — a stacked bar per month. The total is what you
///   spent; the split says how much of it was your own versus your share of a
///   group's. Two series, so there is a legend.
/// * **On what, over time** — one small chart per category rather than five
///   lines on shared axes. Small multiples keep each category legible and mean
///   every mini-chart is a single series, so no two hues ever have to be told
///   apart. Categories past the top few are folded into "Other" rather than
///   given a colour nobody can distinguish.
class SpendTrends extends StatelessWidget {
  final Map<String, dynamic> trends;

  const SpendTrends({super.key, required this.trends});

  /// Categorical slots 1 and 2 of the validated dark palette. Assigned in
  /// fixed order and never cycled: personal is always blue, group always
  /// orange, whichever of them happens to be larger.
  static const Color _personalColour = Color(0xFF3987E5);
  static const Color _groupColour = Color(0xFFD95926);

  /// How many categories get their own chart before the tail is folded up.
  static const int _topCategories = 5;

  List<String> get _months => List<String>.from(trends['months'] ?? const []);
  List<double> get _personal => _series('personal');
  List<double> get _group => _series('group');
  String get _currency => '${trends['currency'] ?? ''}';

  List<double> _series(String key) =>
      ((trends[key] as List?) ?? const [])
          .map((v) => (v as num?)?.toDouble() ?? 0)
          .toList();

  String _money(num? v) =>
      AppUtils.formatCurrency((v ?? 0).toDouble(), currency: _currency);

  /// "2026-08" -> "Aug". The year only appears when the window spans one.
  static String _monthLabel(String key, {bool withYear = false}) {
    const names = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final parts = key.split('-');
    if (parts.length < 2) return key;
    final month = int.tryParse(parts[1]) ?? 0;
    if (month < 1 || month > 12) return key;
    final name = names[month - 1];
    return withYear ? '$name ${parts[0].substring(2)}' : name;
  }

  @override
  Widget build(BuildContext context) {
    final months = _months;
    if (months.isEmpty) return const SizedBox.shrink();

    final total = (trends['grandTotal'] as num?)?.toDouble() ?? 0;
    if (total == 0) {
      return _panel(
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(
            child: Text('No spending recorded in this period',
                style: TextStyle(color: AppTheme.textSecondary)),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMonthlyChart(months),
        const SizedBox(height: 24),
        _buildCategoryTrends(months),
      ],
    );
  }

  Widget _panel({required Widget child, String? title, Widget? trailing}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w600)),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: 16),
          ],
          child,
        ],
      ),
    );
  }

  // ── Monthly spend ──────────────────────────────────────────────────────

  Widget _buildMonthlyChart(List<String> months) {
    final personal = _personal;
    final group = _group;
    final totals = [
      for (var i = 0; i < months.length; i++)
        (i < personal.length ? personal[i] : 0) +
            (i < group.length ? group[i] : 0)
    ];
    final peak = totals.isEmpty
        ? 0.0
        : totals.reduce((a, b) => a > b ? a : b).toDouble();
    // A flat zero axis would divide by zero below; give it a nominal ceiling.
    final maxY = peak <= 0 ? 1.0 : peak * 1.15;
    final spansYears = months.first.substring(0, 4) != months.last.substring(0, 4);

    return _panel(
      title: 'Monthly spend',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                maxY: maxY,
                alignment: BarChartAlignment.spaceAround,
                barTouchData: BarTouchData(
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => AppTheme.backgroundColor,
                    getTooltipItem: (groupData, groupIndex, rod, rodIndex) {
                      final p = groupIndex < personal.length
                          ? personal[groupIndex]
                          : 0.0;
                      final g =
                          groupIndex < group.length ? group[groupIndex] : 0.0;
                      return BarTooltipItem(
                        '${_monthLabel(months[groupIndex], withYear: true)}\n',
                        const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold),
                        children: [
                          TextSpan(
                            text: 'Personal ${_money(p)}\nGroup ${_money(g)}',
                            style: const TextStyle(
                                color: AppTheme.textSecondary, fontSize: 12),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  // Recessive: the grid orients, the bars carry the data.
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: Colors.white.withValues(alpha: 0.06),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles:
                      const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= months.length) {
                          return const SizedBox.shrink();
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _monthLabel(months[i], withYear: spansYears),
                            style: const TextStyle(
                                fontSize: 11, color: AppTheme.textSecondary),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < months.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: totals[i].toDouble(),
                          width: 18,
                          // Rounded only at the data end, anchored to the axis.
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(4)),
                          rodStackItems: _stackFor(
                            i < personal.length ? personal[i] : 0,
                            totals[i].toDouble(),
                            maxY,
                          ),
                          color: Colors.transparent,
                          backDrawRodData: BackgroundBarChartRodData(
                            show: true,
                            toY: maxY,
                            color: Colors.white.withValues(alpha: 0.03),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Two series, so identity is never left to colour alone.
          Row(
            children: [
              _legendSwatch('Personal', _personalColour, _sum(personal)),
              const SizedBox(width: 20),
              _legendSwatch('Group', _groupColour, _sum(group)),
            ],
          ),
        ],
      ),
    );
  }

  double _sum(List<double> values) =>
      values.fold(0.0, (a, b) => a + b);

  /// The two fills of one month's bar, with a hairline of surface between them.
  ///
  /// fl_chart 1.x stack items carry no border, so the gap is made by starting
  /// the upper fill slightly above where the lower one ends. The inset is
  /// derived from the axis so it renders at roughly 2px for the chart's
  /// height, and it is skipped when either half is zero — a gap at the
  /// baseline, or above an empty segment, would read as a missing value.
  List<BarChartRodStackItem> _stackFor(
      double personal, double total, double maxY) {
    final group = total - personal;
    if (personal <= 0) {
      return [BarChartRodStackItem(0, total, _groupColour)];
    }
    if (group <= 0) {
      return [BarChartRodStackItem(0, personal, _personalColour)];
    }
    // 2px against the 200px plot ≈ 1% of the axis.
    final gap = maxY * 0.01;
    return [
      BarChartRodStackItem(0, personal, _personalColour),
      BarChartRodStackItem(personal + gap, total, _groupColour),
    ];
  }

  Widget _legendSwatch(String label, Color colour, double amount) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration:
              BoxDecoration(color: colour, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: const TextStyle(
                fontSize: 12, color: AppTheme.textSecondary)),
        const SizedBox(width: 6),
        // Values wear text ink, not the series colour.
        Text(_money(amount),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      ],
    );
  }

  // ── Category trends (small multiples) ──────────────────────────────────

  Widget _buildCategoryTrends(List<String> months) {
    final all = (trends['categories'] as List?) ?? const [];
    if (all.isEmpty) return const SizedBox.shrink();

    final top = all.take(_topCategories).toList();
    final tail = all.skip(_topCategories).toList();
    final grand = (trends['grandTotal'] as num?)?.toDouble() ?? 0;

    return _panel(
      title: 'By category',
      trailing: Text(
        'last ${months.length} months',
        style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
      ),
      child: Column(
        children: [
          for (final category in top)
            _categoryRow(category, grand, months.length),
          if (tail.isNotEmpty)
            // Folded rather than given hues nobody could tell apart.
            _categoryRow(
              {
                'category': 'Other (${tail.length})',
                'total': tail.fold<double>(
                    0, (sum, c) => sum + ((c['total'] as num?)?.toDouble() ?? 0)),
                'values': [
                  for (var i = 0; i < months.length; i++)
                    tail.fold<double>(0, (sum, c) {
                      // Index defensively: a short series must not blow up the
                      // whole dashboard.
                      final vals = (c['values'] as List?) ?? const [];
                      final v = i < vals.length ? vals[i] as num? : null;
                      return sum + (v?.toDouble() ?? 0);
                    })
                ],
              },
              grand,
              months.length,
              muted: true,
            ),
        ],
      ),
    );
  }

  Widget _categoryRow(
    dynamic category,
    double grand,
    int monthCount, {
    bool muted = false,
  }) {
    final total = (category['total'] as num?)?.toDouble() ?? 0;
    final values = ((category['values'] as List?) ?? const [])
        .map((v) => (v as num?)?.toDouble() ?? 0)
        .toList();
    final share = grand > 0 ? total / grand : 0.0;
    final colour = muted ? AppTheme.textSecondary : _personalColour;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${category['category']}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text(
                  '${_money(total)}  ·  ${(share * 100).round()}%',
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // One mini chart per category: a single series each, so the shape is
          // the only thing being read and no two colours must be compared.
          Expanded(
            flex: 4,
            child: SizedBox(
              height: 34,
              child: values.length < 2
                  ? const SizedBox.shrink()
                  : LineChart(
                      LineChartData(
                        minY: 0,
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineTouchData: const LineTouchData(enabled: false),
                        lineBarsData: [
                          LineChartBarData(
                            spots: [
                              for (var i = 0; i < values.length; i++)
                                FlSpot(i.toDouble(), values[i]),
                            ],
                            isCurved: false,
                            barWidth: 2,
                            color: colour,
                            dotData: FlDotData(
                              // Only the current period gets a marker.
                              checkToShowDot: (spot, _) =>
                                  spot.x == values.length - 1,
                              getDotPainter: (_, __, ___, ____) =>
                                  FlDotCirclePainter(
                                radius: 3,
                                color: colour,
                                strokeWidth: 0,
                              ),
                            ),
                            belowBarData: BarAreaData(
                              show: true,
                              color: colour.withValues(alpha: 0.12),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
