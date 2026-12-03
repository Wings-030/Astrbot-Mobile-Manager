// SPDX-License-Identifier: AGPL-3.0-or-later
enum DemoScenario { normal, empty, degraded, disconnected }

enum DemoServiceStatus { available, offline, failed }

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
  final DateTime lastUpdated;
  final DateTime startedAt;
  final List<DemoActivity> activity;
  final List<DemoService> platforms;
  final List<DemoService> providers;
  final List<DemoPlugin> plugins;
  final List<String> sessions;

  DateTime get observedAt => connected ? now : lastUpdated;

  Iterable<DemoActivity> get todayActivity {
    final serverTime = observedAt.add(demoTimeZone);
    final midnight = DateTime.utc(
      serverTime.year,
      serverTime.month,
      serverTime.day,
    ).subtract(demoTimeZone);
    return activity.where((entry) => !entry.at.isBefore(midnight));
  }

  int get todayMessages =>
      todayActivity.fold(0, (total, entry) => total + entry.messages);

  int get todayTokens =>
      todayActivity.fold(0, (total, entry) => total + entry.tokens);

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
