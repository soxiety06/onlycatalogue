import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../data/admin_repository.dart';
import 'admin_shell_screen.dart';

class AnalyticsTab extends ConsumerWidget {
  const AnalyticsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyticsAsync = ref.watch(adminAnalyticsProvider);

    return analyticsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(
          child: CircularProgressIndicator(color: AppTheme.accentRose),
        ),
      ),
      error: (err, _) => Container(
        padding: const EdgeInsets.all(20),
        decoration: _panelDecoration(),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: AppTheme.accentRose),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Failed to load analytics: $err',
                style: const TextStyle(color: Colors.white),
              ),
            ),
            TextButton(
              onPressed: () => ref.invalidate(adminAnalyticsProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
      data: (summary) {
        final totalViews = summary.totalProfileViews;
        final onlyfansClicks = summary.totalOutboundClicks;
        final conversionRate = totalViews > 0
            ? ((onlyfansClicks / totalViews) * 100).toStringAsFixed(1)
            : '0.0';

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Section: Visitors Trend Chart + Top Models Sidebar
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 820;
                final trendCard = _buildVisitorsTrendCard(summary);
                final topModelsCard = _buildTopModelsCard(summary.topModels);

                if (isNarrow) {
                  return Column(
                    children: [
                      trendCard,
                      const SizedBox(height: 20),
                      topModelsCard,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: trendCard),
                    const SizedBox(width: 20),
                    Expanded(flex: 3, child: topModelsCard),
                  ],
                );
              },
            ),

            const SizedBox(height: 20),

            // Bottom 3 Cards: Directory Summary | Conversions | Engagement
            LayoutBuilder(
              builder: (context, constraints) {
                final isNarrow = constraints.maxWidth < 780;
                final cards = [
                  _buildCatalogMixCard(summary),
                  _buildConversionsCard(onlyfansClicks, conversionRate),
                  _buildDailyBreakdownCard(summary.dailyActivity),
                ];

                if (isNarrow) {
                  return Column(
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        cards[i],
                        if (i < cards.length - 1) const SizedBox(height: 16),
                      ],
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cards[0]),
                    const SizedBox(width: 16),
                    Expanded(child: cards[1]),
                    const SizedBox(width: 16),
                    Expanded(child: cards[2]),
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildVisitorsTrendCard(AdminAnalyticsSummary summary) {
    final entries = summary.dailyActivity.entries.toList();
    final spots = <FlSpot>[
      for (int i = 0; i < entries.length; i++)
        FlSpot(i.toDouble(), entries[i].value.toDouble()),
    ];
    final maxVal = entries.fold<int>(0, (m, e) => e.value > m ? e.value : m);
    final totalEvents = entries.fold<int>(0, (sum, e) => sum + e.value);

    return Container(
      height: 300,
      padding: const EdgeInsets.all(20),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                '7-Day Activity Trend',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.accentCyan.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$totalEvents events (7d)',
                  style: const TextStyle(
                    color: AppTheme.accentCyan,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: spots.isEmpty
                ? const Center(
                    child: Text(
                      'No activity recorded in the last 7 days.',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minY: 0,
                      maxY: (maxVal < 5 ? 5 : maxVal * 1.2),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        getDrawingHorizontalLine: (_) => FlLine(
                          color: Colors.white.withValues(alpha: 0.06),
                          strokeWidth: 1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 38,
                            getTitlesWidget: (val, _) => Text(
                              '${val.toInt()}',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            getTitlesWidget: (val, _) {
                              final i = val.toInt();
                              if (i < 0 || i >= entries.length) {
                                return const SizedBox.shrink();
                              }
                              final raw = entries[i].key;
                              final label =
                                  raw.length >= 10 ? raw.substring(5) : raw;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 10,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      lineBarsData: [
                        LineChartBarData(
                          isCurved: true,
                          preventCurveOverShooting: true,
                          color: AppTheme.accentRose,
                          barWidth: 3.5,
                          dotData: const FlDotData(show: true),
                          belowBarData: BarAreaData(
                            show: true,
                            color: AppTheme.accentRose.withValues(alpha: 0.16),
                          ),
                          spots: spots,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopModelsCard(List<TopModelMetric> topModels) {
    return Container(
      height: 300,
      padding: const EdgeInsets.all(20),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Top Creators (7d)',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: topModels.isEmpty
                ? const Center(
                    child: Text(
                      'No creator telemetry recorded yet.',
                      style: TextStyle(color: Colors.white54, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    itemCount: topModels.length,
                    separatorBuilder: (_, _) => Divider(
                      color: Colors.white.withValues(alpha: 0.06),
                      height: 14,
                    ),
                    itemBuilder: (context, index) {
                      final row = topModels[index];
                      return Row(
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor:
                                AppTheme.accentRose.withValues(alpha: 0.2),
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: AppTheme.accentRose,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              (row['display_name'] ?? 'Creator').toString(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          Text(
                            '${row['events'] ?? 0}',
                            style: const TextStyle(
                              color: AppTheme.accentCyan,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogMixCard(AdminAnalyticsSummary summary) {
    final avgMedia = summary.totalModels > 0
        ? (summary.totalMedia / summary.totalModels).toStringAsFixed(1)
        : '0.0';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Directory Inventory',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 16),
          _metricRow(
              'Active Creators', '${summary.totalModels}', AppTheme.accentCyan),
          const SizedBox(height: 10),
          _metricRow(
              'Published Media', '${summary.totalMedia}', AppTheme.accentRose),
          const SizedBox(height: 10),
          _metricRow('Avg Items / Creator', avgMedia, AppTheme.accentGold),
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value, Color accent) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        Text(
          value,
          style: TextStyle(
            color: accent,
            fontWeight: FontWeight.w800,
            fontSize: 14,
          ),
        ),
      ],
    );
  }

  Widget _buildConversionsCard(int clicks, String rate) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Outbound Clicks (OnlyFans)',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            '$clicks',
            style: const TextStyle(
              color: AppTheme.accentRose,
              fontWeight: FontWeight.w900,
              fontSize: 34,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$rate% click-to-view ratio (7d)',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyBreakdownCard(Map<String, int> dailyActivity) {
    final recent = dailyActivity.entries.toList().reversed.take(4).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Recent Daily Events',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 14),
          if (recent.isEmpty)
            const Text(
              'No events logged yet.',
              style: TextStyle(color: Colors.white54, fontSize: 13),
            )
          else
            for (final entry in recent)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      entry.key,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      '${entry.value} events',
                      style: const TextStyle(
                        color: AppTheme.accentCyan,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  BoxDecoration _panelDecoration() {
    return BoxDecoration(
      color: AppTheme.surfaceElevated,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
    );
  }
}