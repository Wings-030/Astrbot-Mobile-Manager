// SPDX-License-Identifier: AGPL-3.0-or-later
enum DemoScenario { normal, empty, degraded, disconnected }

enum DemoServiceStatus { available, offline, failed }

enum DemoActivityRange { day, week }

typedef DemoService = ({String name, DemoServiceStatus status});

typedef DemoPlugin = ({String name, bool enabled});

typedef DemoActivity = ({DateTime at, int messages, int tokens});

const demoTimeZone = Duration(hours: 8);
final demoStart = DateTime.utc(2026, 12, 3, 4);

class DemoSnapshot {
  const DemoSnapshot({
    required this.scenario,
    required this.connected,
    required this.now,
    required this.lastUpdated,
    required this.startedAt,
    required this.activity,
    required this.platforms,
    required this.providers,
    required this.plugins,
    required this.sessions,
  });

  final DemoScenario scenario;
  final bool connected;
  final DateTime now;
  final DateTime? lastUpdated;
  final DateTime startedAt;
  final List<DemoActivity> activity;
  final List<DemoService> platforms;
  final List<DemoService> providers;
  final List<DemoPlugin> plugins;
  final List<String> sessions;

  DateTime get observedAt => connected ? now : lastUpdated ?? now;

  bool get hasSnapshot => connected || lastUpdated != null;

  DateTime get _serverMidnight {
    final serverTime = observedAt.add(demoTimeZone);
    return DateTime.utc(
      serverTime.year,
      serverTime.month,
      serverTime.day,
    ).subtract(demoTimeZone);
  }

  Iterable<DemoActivity> get todayActivity => _activitySince(_serverMidnight);

  Iterable<DemoActivity> _activitySince(DateTime start) => hasSnapshot
      ? activity.where(
          (entry) => !entry.at.isBefore(start) && !entry.at.isAfter(observedAt),
        )
      : const [];

  int get todayMessages =>
      todayActivity.fold(0, (total, entry) => total + entry.messages);

  int get todayTokens =>
      todayActivity.fold(0, (total, entry) => total + entry.tokens);

  List<DemoActivity> activityBuckets(
    DemoActivityRange range, {
    bool Function(DemoActivity)? include,
  }) {
    final day = range == DemoActivityRange.day;
    final start = day
        ? _serverMidnight
        : _serverMidnight.subtract(const Duration(days: 6));
    final buckets = <DateTime, DemoActivity>{};
    for (final entry in _activitySince(start)) {
      if (include != null && !include(entry)) continue;
      final server = entry.at.add(demoTimeZone);
      final at = DateTime.utc(
        server.year,
        server.month,
        server.day,
        day ? server.hour : 0,
      ).subtract(demoTimeZone);
      final previous = buckets[at];
      buckets[at] = (
        at: at,
        messages: (previous?.messages ?? 0) + entry.messages,
        tokens: (previous?.tokens ?? 0) + entry.tokens,
      );
    }
    return buckets.values.toList()
      ..sort((first, second) => first.at.compareTo(second.at));
  }

  int get onlinePlatforms => _availableCount(platforms);
  int get availableProviders => _availableCount(providers);
  int get enabledPlugins => plugins.where((plugin) => plugin.enabled).length;

  bool get hasServiceFailures =>
      platforms.any(_hasFailed) || providers.any(_hasFailed);

  static bool _hasFailed(DemoService service) =>
      service.status == DemoServiceStatus.failed;

  static int _availableCount(List<DemoService> services) => services
      .where((service) => service.status == DemoServiceStatus.available)
      .length;
}

DemoSnapshot demoSample(DemoScenario scenario) {
  final empty = scenario == DemoScenario.empty;
  final degraded = scenario == DemoScenario.degraded;
  final degradedStatus = degraded
      ? DemoServiceStatus.failed
      : DemoServiceStatus.available;

  return DemoSnapshot(
    scenario: scenario,
    connected: scenario != DemoScenario.disconnected,
    now: demoStart,
    lastUpdated: demoStart,
    startedAt: demoStart.subtract(const Duration(days: 7, hours: 12)),
    activity: empty
        ? const []
        : List.unmodifiable([
            (
              at: demoStart.subtract(const Duration(days: 6)),
              messages: 1040,
              tokens: 65200,
            ),
            (
              at: demoStart.subtract(const Duration(days: 5)),
              messages: 1210,
              tokens: 74900,
            ),
            (
              at: demoStart.subtract(const Duration(days: 4)),
              messages: 970,
              tokens: 62000,
            ),
            (
              at: demoStart.subtract(const Duration(days: 3)),
              messages: 1420,
              tokens: 90700,
            ),
            (
              at: demoStart.subtract(const Duration(days: 2)),
              messages: 1180,
              tokens: 78100,
            ),
            (
              at: demoStart.subtract(const Duration(days: 1)),
              messages: 1370,
              tokens: 87600,
            ),
            (at: DateTime.utc(2026, 12, 2, 23), messages: 110, tokens: 7100),
            (at: DateTime.utc(2026, 12, 3), messages: 178, tokens: 11300),
            (at: DateTime.utc(2026, 12, 3, 1), messages: 226, tokens: 14800),
            (at: DateTime.utc(2026, 12, 3, 2), messages: 257, tokens: 16100),
            (at: DateTime.utc(2026, 12, 3, 3), messages: 291, tokens: 19500),
            (at: demoStart, messages: 222, tokens: 13800),
          ]),
    platforms: empty
        ? const []
        : List.unmodifiable([
            (name: 'Telegram', status: DemoServiceStatus.available),
            (name: '微信', status: degradedStatus),
            (name: 'Discord', status: DemoServiceStatus.offline),
          ]),
    providers: empty
        ? const []
        : List.unmodifiable([
            (name: '对话模型', status: DemoServiceStatus.available),
            (name: '向量模型', status: DemoServiceStatus.available),
            (name: '重排模型', status: DemoServiceStatus.available),
            (name: '视觉模型', status: degradedStatus),
          ]),
    plugins: empty
        ? const []
        : const [
            (name: '天气查询', enabled: true),
            (name: '链接预览', enabled: true),
            (name: '文本翻译', enabled: true),
            (name: '新闻摘要', enabled: true),
            (name: '消息引用', enabled: true),
            (name: '图片描述', enabled: true),
            (name: '日历提醒', enabled: true),
            (name: '单词卡片', enabled: true),
            (name: '关键词订阅', enabled: true),
            (name: '知识检索', enabled: true),
            (name: '群聊摘要', enabled: true),
            (name: '语音转写', enabled: true),
            (name: '待办清单', enabled: false),
          ],
    sessions: empty ? const [] : const ['每周资讯整理', '旅行清单', '插件配置笔记'],
  );
}
