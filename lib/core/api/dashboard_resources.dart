// SPDX-License-Identifier: AGPL-3.0-or-later
typedef ResourceUsage = ({int used, int total});

class HostResources {
  const HostResources({
    required this.uptimeSeconds,
    required this.cpuPercent,
    required this.memory,
    this.disk,
  });

  final int uptimeSeconds;
  final double cpuPercent;
  final ResourceUsage memory;
  final ResourceUsage? disk;

  static HostResources? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final uptime = _nonnegativeInt(value['uptime_seconds']);
    final cpu = _percent(value['cpu_percent']);
    final memory = _usage(value['memory']);
    if (uptime == null || cpu == null || memory == null) return null;
    return HostResources(
      uptimeSeconds: uptime,
      cpuPercent: cpu,
      memory: memory,
      disk: _usage(value['disk']),
    );
  }

  Map<String, Object?> toJson() => {
    'uptime_seconds': uptimeSeconds,
    'cpu_percent': cpuPercent,
    'memory': {'used': memory.used, 'total': memory.total},
    if (disk case final usage?)
      'disk': {'used': usage.used, 'total': usage.total},
  };
}

class ProcessResources {
  const ProcessResources({
    required this.cpuPercent,
    required this.memoryMib,
    required this.threads,
  });

  final double cpuPercent;
  final int memoryMib;
  final int threads;

  static ProcessResources? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final cpu = _percent(value['cpu_percent']);
    final memory = value['memory'];
    final rss = memory is Map ? _nonnegativeInt(memory['process']) : null;
    final threads = _nonnegativeInt(value['thread_count']);
    if (cpu == null || rss == null || threads == null) return null;
    return ProcessResources(cpuPercent: cpu, memoryMib: rss, threads: threads);
  }

  Map<String, Object?> toJson() => {
    'cpu_percent': cpuPercent,
    'memory': {'process': memoryMib},
    'thread_count': threads,
  };
}

int? _nonnegativeInt(Object? value) =>
    value is int && value >= 0 ? value : null;

double? _percent(Object? value) =>
    value is num && value >= 0 && value <= 100 ? value.toDouble() : null;

ResourceUsage? _usage(Object? value) {
  if (value is! Map) return null;
  final used = _nonnegativeInt(value['used']);
  final total = _nonnegativeInt(value['total']);
  if (used == null || total == null || used > total) return null;
  return (used: used, total: total);
}
