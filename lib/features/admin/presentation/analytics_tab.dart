import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/supabase_config.dart';
import '../../../core/theme/app_theme.dart';

enum AnalyticsRange {
  day('24h', Duration(hours: 24), 'Last 24 hours'),
  week('7d', Duration(days: 7), 'Last 7 days'),
  month('30d', Duration(days: 30), 'Last 30 days');

  const AnalyticsRange(this.shortLabel, this.duration, this.description);

  final String shortLabel;
  final Duration duration;
  final String description;
}

class _AnalyticsRangeNotifier extends Notifier<AnalyticsRange> {
  @override
  AnalyticsRange build() => AnalyticsRange.week;

  void setRange(AnalyticsRange range) => state = range;
}

final selectedAnalyticsRangeProvider =
    NotifierProvider<_AnalyticsRangeNotifier, AnalyticsRange>(
  _AnalyticsRangeNotifier.new,
);

class _CreatorLinkStats {
  final String modelId;
  final String name;
  final String handle;
  final String avatarUrl;
  int views = 0;
  int exclusiveClicks = 0;
  int socialClicks = 0;
  final Map<String, int> clicksByLabel = {};

  _CreatorLinkStats({
    required this.modelId,
    required this.name,
    required this.handle,
    required this.avatarUrl,
  });

  int get totalClicks => exclusiveClicks + socialClicks;
}

class _AnalyticsDashboardData {
  final AnalyticsRange range;
  final int onlineUsersCount;
  final int totalEvents;
  final int totalProfileViews;
  final int totalExclusiveClicks;
  final int totalSocialClicks;
  final Map<String, int> deviceCounts;
  final Map<String, int> locationCounts;
  final List<_CreatorLinkStats> creatorStats;
  final DateTime fetchedAt;

  const _AnalyticsDashboardData({
    required this.range,
    required this.onlineUsersCount,
    required this.totalEvents,
    required this.totalProfileViews,
    required this.totalExclusiveClicks,
    required this.totalSocialClicks,
    required this.deviceCounts,
    required this.locationCounts,
    required this.creatorStats,
    required this.fetchedAt,
  });
}

final adminAnalyticsProvider =
    FutureProvider.autoDispose<_AnalyticsDashboardData>((ref) async {
  final range = ref.watch(selectedAnalyticsRangeProvider);
  final client = SupabaseConfig.clientOrNull ?? Supabase.instance.client;

  // 1. Load all creators so we can map model_id -> display_name / handle / avatar
  final modelsRaw = await client
      .from('models')
      .select('id, display_name, handle, cover_front_url, view_count')
      .order('created_at', ascending: false);

  final statsByModel = <String, _CreatorLinkStats>{};
  for (final row in (modelsRaw as List<dynamic>)) {
    final map = Map<String, dynamic>.from(row as Map);
    final id = map['id']?.toString() ?? '';
    if (id.isEmpty) continue;
    statsByModel[id] = _CreatorLinkStats(
      modelId: id,
      name: (map['display_name'] as String? ?? 'Unknown').trim(),
      handle: (map['handle'] as String? ?? '').trim(),
      avatarUrl: (map['cover_front_url'] as String? ?? '').trim(),
    );
  }

  // 2. Fetch analytics events within the selected date range
  final nowUtc = DateTime.now().toUtc();
  final rangeStartIso = nowUtc.subtract(range.duration).toIso8601String();

  final eventsRaw = await client
      .from('analytics_events')
      .select('id, model_id, event_type, metadata, created_at')
      .gte('created_at', rangeStartIso)
      .order('created_at', ascending: false)
      .limit(5000);

  final onlineCutoff = nowUtc.subtract(const Duration(minutes: 5));

  final activeSessions = <String>{};
  final deviceCounts = <String, int>{'Mobile': 0, 'Desktop': 0};
  final locationCounts = <String, int>{};

  int totalProfileViews = 0;
  int totalExclusiveClicks = 0;
  int totalSocialClicks = 0;

  final eventsList = eventsRaw as List<dynamic>;
  for (final raw in eventsList) {
    final event = Map<String, dynamic>.from(raw as Map);
    final eventType = (event['event_type'] as String? ?? '').toLowerCase();
    final modelId = event['model_id']?.toString() ?? '';
    final createdAtStr = event['created_at']?.toString() ?? '';
    final createdAt = DateTime.tryParse(createdAtStr)?.toUtc();

    final meta = event['metadata'] is Map
        ? Map<String, dynamic>.from(event['metadata'] as Map)
        : <String, dynamic>{};

    // Active / Online users in the last 5 minutes
    if (createdAt != null && createdAt.isAfter(onlineCutoff)) {
      final sessionId = (meta['session_id'] as String? ?? '').trim();
      final fallbackKey = sessionId.isNotEmpty
          ? sessionId
          : '${meta['country'] ?? 'anon'}_${meta['device'] ?? 'web'}_${event['id']}';
      activeSessions.add(fallbackKey);
    }

    // Device aggregation
    final rawDevice = (meta['device'] as String? ?? '').trim();
    if (rawDevice.isNotEmpty) {
      final normalizedDevice =
          rawDevice.toLowerCase().contains('mobile') ? 'Mobile' : 'Desktop';
      deviceCounts[normalizedDevice] =
          (deviceCounts[normalizedDevice] ?? 0) + 1;
    }

    // Location aggregation
    final rawCountry =
        (meta['country'] as String? ?? meta['country_code'] as String? ?? '')
            .trim()
            .toUpperCase();
    if (rawCountry.isNotEmpty && rawCountry != 'UNKNOWN') {
      locationCounts[rawCountry] = (locationCounts[rawCountry] ?? 0) + 1;
    }

    // Per-profile metrics & link clicks
    final creator = statsByModel[modelId];
    if (eventType == 'profile_view' || eventType == 'page_view') {
      totalProfileViews++;
      creator?.views++;
    } else if (eventType == 'exclusive_click') {
      totalExclusiveClicks++;
      if (creator != null) {
        creator.exclusiveClicks++;
        creator.clicksByLabel['Exclusive VIP'] =
            (creator.clicksByLabel['Exclusive VIP'] ?? 0) + 1;
      }
    } else if (eventType == 'social_click' || eventType == 'link_click') {
      totalSocialClicks++;
      if (creator != null) {
        creator.socialClicks++;
        final label = (meta['link_label'] as String? ?? 'Social Link').trim();
        final safeLabel = label.isNotEmpty ? label : 'Social Link';
        creator.clicksByLabel[safeLabel] =
            (creator.clicksByLabel[safeLabel] ?? 0) + 1;
      }
    }
  }

  final sortedCreators = statsByModel.values.toList()
    ..sort((a, b) {
      final clickDiff = b.totalClicks.compareTo(a.totalClicks);
      if (clickDiff != 0) return clickDiff;
      return b.views.compareTo(a.views);
    });

  final sortedLocations = Map.fromEntries(
    locationCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value)),
  );

  return _AnalyticsDashboardData(
    range: range,
    onlineUsersCount: activeSessions.length,
    totalEvents: eventsList.length,
    totalProfileViews: totalProfileViews,
    totalExclusiveClicks: totalExclusiveClicks,
    totalSocialClicks: totalSocialClicks,
    deviceCounts: deviceCounts,
    locationCounts: sortedLocations,
    creatorStats: sortedCreators,
    fetchedAt: DateTime.now(),
  );
});

class AnalyticsTab extends ConsumerStatefulWidget {
  const AnalyticsTab({super.key});

  @override
  ConsumerState<AnalyticsTab> createState() => _AnalyticsTabState();
}

class _AnalyticsTabState extends ConsumerState<AnalyticsTab> {
  Timer? _autoRefreshTimer;

  @override
  void initState() {
    super.initState();
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        ref.invalidate(adminAnalyticsProvider);
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedRange = ref.watch(selectedAnalyticsRangeProvider);
    final analyticsAsync = ref.watch(adminAnalyticsProvider);

    return analyticsAsync.when(
      loading: () => const Center(
        child: CircularProgressIndicator(color: AppTheme.accentRose),
      ),
      error: (err, _) => Center(
        child: Container(
          padding: const EdgeInsets.all(20),
          margin: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppTheme.surfaceElevated,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Failed to load analytics: $err',
                style: const TextStyle(color: Colors.white),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accentRose,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => ref.invalidate(adminAnalyticsProvider),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (data) {
        final totalDeviceEvents =
            data.deviceCounts.values.fold<int>(0, (sum, v) => sum + v);
        final totalLocationEvents =
            data.locationCounts.values.fold<int>(0, (sum, v) => sum + v);

        return RefreshIndicator(
          color: AppTheme.accentRose,
          onRefresh: () async => ref.invalidate(adminAnalyticsProvider),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Header Bar with 24h / 7d / 30d Range Selector & Refresh Button
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Live Traffic & Engagement',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${selectedRange.description} • Online users active in last 5 min',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // 24h / 7d / 30d Segmented Filter Pills
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceElevated,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: AnalyticsRange.values.map((range) {
                                  final isSelected = selectedRange == range;
                                  return GestureDetector(
                                    onTap: () => ref
                                        .read(selectedAnalyticsRangeProvider
                                            .notifier)
                                        .setRange(range),
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 180),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppTheme.accentRose
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        range.shortLabel,
                                        style: TextStyle(
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.white70,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton.icon(
                              onPressed: () =>
                                  ref.invalidate(adminAnalyticsProvider),
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Refresh'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.surfaceElevated,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: Colors.white.withValues(alpha: 0.14),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // 1. Top KPI Row
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 720;
                        return GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: isNarrow ? 2 : 4,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: isNarrow ? 1.55 : 1.75,
                          children: [
                            _KpiCard(
                              title: 'Active / Online Now',
                              value: '${data.onlineUsersCount}',
                              subtitle: 'Live in last 5m',
                              icon: Icons.sensors_rounded,
                              accent: const Color(0xFF22C55E),
                              isLive: true,
                            ),
                            _KpiCard(
                              title: 'Profile Views',
                              value: '${data.totalProfileViews}',
                              subtitle: selectedRange.description,
                              icon: Icons.visibility_rounded,
                              accent: AppTheme.accentCyan,
                            ),
                            _KpiCard(
                              title: 'Exclusive VIP Clicks',
                              value: '${data.totalExclusiveClicks}',
                              subtitle: selectedRange.description,
                              icon: Icons.star_rounded,
                              accent: AppTheme.accentGold,
                            ),
                            _KpiCard(
                              title: 'Social Link Clicks',
                              value: '${data.totalSocialClicks}',
                              subtitle: selectedRange.description,
                              icon: Icons.open_in_new_rounded,
                              accent: AppTheme.accentRose,
                            ),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 18),

                    // 2. Devices & Visitor Locations Side-by-Side
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isNarrow = constraints.maxWidth < 760;
                        final devicePanel = _SectionPanel(
                          title: 'Devices (${selectedRange.shortLabel})',
                          icon: Icons.devices_rounded,
                          accent: AppTheme.accentCyan,
                          child: totalDeviceEvents == 0
                              ? const _EmptyHint(
                                  'No device telemetry recorded in this window.',
                                )
                              : Column(
                                  children: data.deviceCounts.entries.map((e) {
                                    final pct = totalDeviceEvents > 0
                                        ? (e.value / totalDeviceEvents)
                                        : 0.0;
                                    final isMobile = e.key == 'Mobile';
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 12),
                                      child: _ProgressMetricRow(
                                        icon: isMobile
                                            ? Icons.smartphone_rounded
                                            : Icons.computer_rounded,
                                        label: e.key,
                                        count: e.value,
                                        percentage: pct,
                                        color: isMobile
                                            ? AppTheme.accentRose
                                            : AppTheme.accentCyan,
                                      ),
                                    );
                                  }).toList(),
                                ),
                        );

                        final locationPanel = _SectionPanel(
                          title:
                              'Visitor Locations (${selectedRange.shortLabel})',
                          icon: Icons.public_rounded,
                          accent: AppTheme.accentGold,
                          child: data.locationCounts.isEmpty
                              ? const _EmptyHint(
                                  'No country data recorded in this window.',
                                )
                              : Column(
                                  children: data.locationCounts.entries
                                      .take(6)
                                      .map((e) {
                                    final pct = totalLocationEvents > 0
                                        ? (e.value / totalLocationEvents)
                                        : 0.0;
                                    return Padding(
                                      padding:
                                          const EdgeInsets.only(bottom: 10),
                                      child: _ProgressMetricRow(
                                        icon: Icons.location_on_rounded,
                                        label: _countryDisplayName(e.key),
                                        count: e.value,
                                        percentage: pct,
                                        color: AppTheme.accentGold,
                                      ),
                                    );
                                  }).toList(),
                                ),
                        );

                        if (isNarrow) {
                          return Column(
                            children: [
                              devicePanel,
                              const SizedBox(height: 16),
                              locationPanel,
                            ],
                          );
                        }

                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: devicePanel),
                            const SizedBox(width: 16),
                            Expanded(child: locationPanel),
                          ],
                        );
                      },
                    ),

                    const SizedBox(height: 18),

                    // 3. Link Clicks per Profile (Mobile-Responsive Stacked Header + Badges)
                    _SectionPanel(
                      title:
                          'Link Clicks per Profile (${selectedRange.shortLabel})',
                      icon: Icons.ads_click_rounded,
                      accent: AppTheme.accentRose,
                      child: data.creatorStats.isEmpty
                          ? const _EmptyHint('No creator profiles found.')
                          : Column(
                              children: data.creatorStats.map((creator) {
                                final ctr = creator.views > 0
                                    ? ((creator.totalClicks / creator.views) *
                                            100)
                                        .toStringAsFixed(1)
                                    : '0.0';

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.04),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color:
                                          Colors.white.withValues(alpha: 0.08),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Row 1: Avatar + Full-Width Name & @Handle
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 20,
                                            backgroundColor: AppTheme.cardFill,
                                            backgroundImage:
                                                creator.avatarUrl.isNotEmpty
                                                    ? NetworkImage(
                                                        creator.avatarUrl,
                                                      )
                                                    : null,
                                            child: creator.avatarUrl.isEmpty
                                                ? Text(
                                                    creator.name.isNotEmpty
                                                        ? creator.name[0]
                                                            .toUpperCase()
                                                        : '?',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  )
                                                : null,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  creator.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 14.5,
                                                  ),
                                                ),
                                                if (creator.handle.isNotEmpty)
                                                  Text(
                                                    '@${creator.handle}',
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white54,
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),

                                      const SizedBox(height: 10),

                                      // Row 2: Stat Badges (Full Width on Mobile & Desktop)
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          _StatBadge(
                                            label: 'Views',
                                            value: '${creator.views}',
                                            color: AppTheme.accentCyan,
                                          ),
                                          _StatBadge(
                                            label: 'VIP Clicks',
                                            value:
                                                '${creator.exclusiveClicks}',
                                            color: AppTheme.accentGold,
                                          ),
                                          _StatBadge(
                                            label: 'Social Clicks',
                                            value: '${creator.socialClicks}',
                                            color: AppTheme.accentRose,
                                          ),
                                          _StatBadge(
                                            label: 'CTR',
                                            value: '$ctr%',
                                            color: const Color(0xFF22C55E),
                                          ),
                                        ],
                                      ),

                                      if (creator.clicksByLabel.isNotEmpty) ...[
                                        const SizedBox(height: 10),
                                        Wrap(
                                          spacing: 6,
                                          runSpacing: 6,
                                          children: creator
                                              .clicksByLabel.entries
                                              .map((entry) {
                                            return Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 9,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.black
                                                    .withValues(alpha: 0.35),
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                border: Border.all(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.1),
                                                ),
                                              ),
                                              child: Text(
                                                '${entry.key}: ${entry.value}',
                                                style: const TextStyle(
                                                  color: Colors.white70,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            );
                                          }).toList(),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _countryDisplayName(String code) {
    const names = {
      'US': 'United States (US)',
      'GB': 'United Kingdom (GB)',
      'CA': 'Canada (CA)',
      'AU': 'Australia (AU)',
      'DE': 'Germany (DE)',
      'FR': 'France (FR)',
      'PH': 'Philippines (PH)',
      'IN': 'India (IN)',
      'BR': 'Brazil (BR)',
      'MX': 'Mexico (MX)',
      'ES': 'Spain (ES)',
      'IT': 'Italy (IT)',
      'NL': 'Netherlands (NL)',
      'JP': 'Japan (JP)',
      'SG': 'Singapore (SG)',
    };
    return names[code] ?? code;
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final bool isLive;

  const _KpiCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.accent,
    this.isLive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 15, color: accent),
              ),
            ],
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.5,
            ),
          ),
          Row(
            children: [
              if (isLive) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
              ],
              Text(
                subtitle,
                style: TextStyle(
                  color: isLive ? accent : Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionPanel extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final Widget child;

  const _SectionPanel({
    required this.title,
    required this.icon,
    required this.accent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _ProgressMetricRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final double percentage;
  final Color color;

  const _ProgressMetricRow({
    required this.icon,
    required this.label,
    required this.count,
    required this.percentage,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pctText = '${(percentage * 100).toStringAsFixed(0)}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '$count ($pctText)',
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percentage.clamp(0.0, 1.0),
            minHeight: 7,
            backgroundColor: Colors.white.withValues(alpha: 0.08),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

class _StatBadge extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatBadge({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final String message;
  const _EmptyHint(this.message);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        message,
        style: const TextStyle(color: Colors.white54, fontSize: 12.5),
      ),
    );
  }
}