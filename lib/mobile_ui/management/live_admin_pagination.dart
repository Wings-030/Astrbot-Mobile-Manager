// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:cupertino_ui/cupertino_ui.dart';

import '../../core/api/dashboard_protocol.dart';
import '../../data/management/live_core_management_repository.dart';
import '../components/preview_page.dart';
import '../components/preview_style.dart';
import '../connected/dashboard_feedback.dart';
import '../connected/dashboard_session.dart';
import 'live_admin_widgets.dart';

class LiveAdminPagination extends StatefulWidget {
  const LiveAdminPagination({
    super.key,
    required this.title,
    required this.load,
    required this.name,
    required this.open,
    this.controls,
    this.detail,
    this.search = false,
    this.items = 'items',
  });

  final String title;
  final Future<ConfigMap> Function(int page, String query) load;
  final String Function(ConfigMap) name;
  final String? Function(ConfigMap)? detail;
  final AdminItemOpener<ConfigMap> open;
  final List<Widget> Function(
    BuildContext context,
    AdminRunner run,
    VoidCallback changed,
    VoidCallback resetPage,
  )?
  controls;
  final bool search;
  final String items;

  @override
  State<LiveAdminPagination> createState() => _LiveAdminPaginationState();
}

class _LiveAdminPaginationState extends State<LiveAdminPagination> {
  int _page = 1;
  String _query = '';
  bool _busy = false;
  bool _needsReload = false;
  Future<ConfigMap>? _future;
  int? _loadedLease;
  int _readGeneration = 0;
  int _selection = 0;
  bool _online = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final connection = DashboardConnectionScope.maybeOf(context);
    _online = connection == null || connection.lease != null;
    final visible =
        TickerMode.valuesOf(context).enabled &&
        ModalRoute.isCurrentOf(context) == true;
    final lease = connection?.lease;
    if (_online && (_future == null || (visible && lease != _loadedLease))) {
      _loadedLease = lease;
      final read = _future = _load();
      waitForAdminRead(read);
    }
  }

  Future<ConfigMap> _load() async {
    final generation = ++_readGeneration;
    var page = _page;
    final query = _query;
    var data = await widget.load(page, query);
    final size = data['page_size'] ?? data['limit'];
    final total = data['total'];
    if (page > 1 && size is int && size > 0 && total is int && total >= 0) {
      final lastPage = total == 0 ? 1 : (total + size - 1) ~/ size;
      if (lastPage < page &&
          mounted &&
          _online &&
          _readGeneration == generation) {
        page = lastPage;
        data = await widget.load(page, query);
        if (mounted && _online && _readGeneration == generation) _page = page;
      }
    }
    return {
      ...data,
      'page': page,
      widget.items: managementRows(data[widget.items]),
    };
  }

  Future<void> _reload() async {
    if (!mounted || !_online) return;
    final read = _load();
    setState(() {
      _future = read;
    });
    await waitForAdminRead(read);
  }

  void _changePage(int page) {
    if (!mounted || !_online) return;
    _page = page;
    _selection++;
    _reload();
  }

  void _changed() {
    if (!mounted) return;
    if (_busy) {
      _needsReload = true;
      return;
    }
    _reload();
  }

  Future<void> _run(AdminOperation request) async {
    if (_busy || !_online) return;
    setState(() => _busy = true);
    try {
      await request();
    } on AstrBotApiException catch (error) {
      if (mounted) await dashboardMessage(context, error.problem.message);
      if (error.problem == AstrBotApiProblem.resultUnknown) _changed();
    } on FormatException {
      if (mounted) await dashboardMessage(context, '无法识别请求数据。');
    } finally {
      if (mounted) {
        final reload = _needsReload;
        _needsReload = false;
        setState(() => _busy = false);
        if (reload) _reload();
      }
    }
  }

  @override
  Widget build(BuildContext context) => PreviewPage(
    title: widget.title,
    onRefresh: _reload,
    trailing: _busy ? const CupertinoActivityIndicator() : null,
    sections: [
      if (!_online)
        PreviewSection(
          rows: [PreviewRow(label: _future == null ? '等待面板连接' : '显示上次读取的数据')],
        ),
      if (_online && widget.controls != null)
        PreviewSection(
          rows: widget.controls!(context, _run, _changed, () => _changePage(1)),
        ),
      if (widget.search)
        PreviewSection(
          rows: [
            PreviewRow(
              label: '搜索',
              detail: _query.isEmpty ? null : _query,
              onTap: _busy || !_online
                  ? null
                  : () async {
                      final query = await adminInput<String>(
                        context,
                        '搜索关键词',
                        initial: _query,
                      );
                      if (!mounted ||
                          !_online ||
                          query == null ||
                          query.trim() == _query) {
                        return;
                      }
                      _query = query.trim();
                      _changePage(1);
                    },
            ),
          ],
        ),
      if (_future case final future?)
        KeyedSubtree(
          key: const ValueKey('resources'),
          child: DashboardData(
            key: ValueKey(_selection),
            future: future,
            onRetry: _online ? _reload : null,
            keepDataOnError: true,
            builder: (_, data) {
              final page = data['page'] as int;
              final rows = managementRows(data[widget.items]);
              final total = data['total'];
              final size = data['page_size'] ?? data['limit'];
              final more = total is num && size is num
                  ? page * size < total
                  : data['has_more'] == true;
              return Column(
                children: [
                  PreviewSection(
                    rows: [
                      if (rows.isEmpty) const PreviewRow(label: '暂无记录'),
                      for (final row in rows)
                        PreviewRow(
                          label: widget.name(row),
                          detail: widget.detail?.call(row),
                          onTap: _busy || !_online
                              ? null
                              : () => _run(
                                  () => widget.open(context, row, _changed),
                                ),
                        ),
                    ],
                  ),
                  const SizedBox(height: PreviewStyle.sectionGap),
                  PreviewSection(
                    rows: [
                      PreviewRow(
                        label: '第 $page 页',
                        value: total is num ? '共 $total 项' : null,
                      ),
                      if (page > 1)
                        PreviewRow(
                          label: '上一页',
                          onTap: _busy || !_online
                              ? null
                              : () => _changePage(page - 1),
                        ),
                      if (more)
                        PreviewRow(
                          label: '下一页',
                          onTap: _busy || !_online
                              ? null
                              : () => _changePage(page + 1),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
    ],
  );
}
