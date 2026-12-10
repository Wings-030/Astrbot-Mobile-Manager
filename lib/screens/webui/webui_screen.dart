// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'web_downloads.dart';

class WebUiScreen extends StatefulWidget {
  const WebUiScreen({
    super.key,
    required this.origin,
    required this.online,
    this.active = true,
    this.onClose,
    required this.refresh,
    this.entry,
    this.onRetire,
  });

  final Uri origin;
  final bool online;
  final bool active;
  final VoidCallback? onClose;
  final ValueNotifier<int> refresh;
  final ({int revision, String fragment})? entry;
  final void Function(Future<void> Function())? onRetire;

  static Future<void> clearWebsiteData() async {
    final browser = WebViewController();
    await WebViewCookieManager().clearCookies();
    await browser.clearLocalStorage();
    await browser.clearCache();
  }

  @override
  State<WebUiScreen> createState() => _WebUiScreenState();
}

class _WebUiScreenState extends State<WebUiScreen> {
  late final WebViewController _browser;
  AndroidDownloads? _downloads;
  Uri? _lastPage;
  int? _openedEntryRevision;
  bool _ready = false;
  bool _failed = false;
  bool _loading = true;
  bool _goingBack = false;
  bool _canGoBack = false;
  Future<void>? _retirement;

  @override
  void initState() {
    super.initState();
    _browser = WebViewController(
      onPermissionRequest: (request) => unawaited(request.deny()),
    );
    widget.refresh.addListener(_refresh);
    unawaited(_setup());
  }

  Future<void> _setup() async {
    try {
      await _browser.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted) return;
      await _browser.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri != null && isDashboardUri(widget.origin, uri)) {
              return widget.online
                  ? NavigationDecision.navigate
                  : NavigationDecision.prevent;
            }
            // Subframes are left to the dashboard's own policy. External main
            // frames never share this browser instance with dashboard credentials.
            return !request.isMainFrame
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _failed = false;
              });
            }
          },
          onUrlChange: (url) {
            if (!mounted) return;
            final page = Uri.tryParse(url.url ?? '');
            if (page != null && isDashboardUri(widget.origin, page)) {
              _lastPage = page;
            }
            if (widget.onClose == null) unawaited(_updateHistory());
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() => _loading = false);
            if (widget.onClose == null) unawaited(_updateHistory());
            final page = Uri.tryParse(url);
            if (page != null && isDashboardUri(widget.origin, page)) {
              _lastPage = page;
              unawaited(_downloads?.installScript());
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) _showPageFailure();
          },
        ),
      );
      if (!mounted) return;
      final platform = _browser.platform;
      if (platform is AndroidWebViewController) {
        await platform.setAllowFileAccess(false);
        await platform.setGeolocationEnabled(false);
        await platform.setOnShowFileSelector((params) async {
          if (!mounted || !widget.online) return [];
          try {
            final files = await webFiles.invokeListMethod<String>('pickFiles', {
              'accept': params.acceptTypes,
              'multiple': params.mode == FileSelectorMode.openMultiple,
            });
            return mounted && widget.online ? files ?? [] : [];
          } on PlatformException {
            _message('无法打开系统文件选择器。');
            return [];
          }
        });
        if (!mounted) return;
        final downloads = _downloads = AndroidDownloads(
          _browser,
          platform.webViewIdentifier,
          widget.origin,
          isActive: () => mounted && widget.online,
          message: _message,
        );
        await downloads.attach();
      } else if (platform is WebKitWebViewController) {
        await platform.setAllowsBackForwardNavigationGestures(true);
        if (!mounted) return;
        await webFiles.invokeMethod<void>('attach', {
          'id': platform.webViewIdentifier,
          'port': widget.origin.port,
        });
      }
      if (!mounted) return;
      _ready = true;
      if (widget.online) await _loadEntry();
    } catch (_) {
      _showPageFailure();
    }
  }

  void _showPageFailure() {
    if (mounted) {
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _message(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _back() async {
    if (_goingBack) return;
    _goingBack = true;
    try {
      if (widget.online && _ready && await _browser.canGoBack()) {
        if (mounted && widget.active && widget.online) await _browser.goBack();
        return;
      }
    } on PlatformException {
      // The native view may have been released by the OS.
    } finally {
      _goingBack = false;
    }
    if (mounted && widget.active) widget.onClose?.call();
  }

  Future<void> _updateHistory() async {
    if (!mounted) return;
    try {
      final canGoBack = await _browser.canGoBack();
      if (mounted && _canGoBack != canGoBack) {
        setState(() => _canGoBack = canGoBack);
      }
    } on PlatformException {
      // The native view may have been released by the OS.
    }
  }

  @override
  void didUpdateWidget(WebUiScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.online &&
        _ready &&
        widget.entry?.revision != _openedEntryRevision) {
      unawaited(_loadEntry());
    } else if (widget.online &&
        !oldWidget.online &&
        (_failed || _lastPage == null)) {
      _refresh();
    }
  }

  Future<void> _loadEntry() async {
    final entry = widget.entry;
    final previous = _openedEntryRevision;
    _openedEntryRevision = entry?.revision;
    final url = entry == null
        ? widget.origin
        : widget.origin.replace(fragment: entry.fragment);
    try {
      if (entry != null && _lastPage != null && !_failed) {
        final current = Uri.tryParse(await _browser.currentUrl() ?? '');
        if (!mounted || widget.entry?.revision != entry.revision) return;
        if (current == url) return;
        if (!widget.online) {
          _openedEntryRevision = previous;
          return;
        }
      }
      await _browser.loadRequest(url);
    } on PlatformException {
      if (_openedEntryRevision == entry?.revision) {
        _openedEntryRevision = previous;
        _showPageFailure();
      }
    }
  }

  void _refresh() {
    if (!widget.online || !mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    if (!_ready) {
      unawaited(_setup());
      return;
    }
    unawaited(_reload());
  }

  Future<void> _reload() async {
    try {
      if (widget.entry?.revision != _openedEntryRevision) {
        await _loadEntry();
        return;
      }
      final page = await _browser.currentUrl();
      final url = Uri.tryParse(page ?? '');
      if (!mounted || !widget.online) return;
      if (url != null &&
          isDashboardUri(widget.origin, url) &&
          _lastPage != null) {
        await _browser.reload();
      } else {
        final entry = widget.entry;
        await _browser.loadRequest(
          _lastPage ??
              (entry == null
                  ? widget.origin
                  : widget.origin.replace(fragment: entry.fragment)),
        );
      }
    } catch (_) {
      _showPageFailure();
    }
  }

  Future<void> _retire() =>
      _retirement ??= _unloadPage().onError((Object error, StackTrace stack) {
        _retirement = null;
        Error.throwWithStackTrace(error, stack);
      });

  Future<void> _unloadPage() async {
    const blankPage = 'about:blank';
    final unloaded = Completer<void>();
    // A detached platform view can outlive its Flutter widget. Replace the
    // old document before clearing the shared cookie and storage stores.
    await _browser.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) => request.url == blankPage
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
        onPageFinished: (url) {
          if (url == blankPage && !unloaded.isCompleted) unloaded.complete();
        },
      ),
    );
    await _browser.loadRequest(Uri.parse(blankPage));
    await unloaded.future.timeout(const Duration(seconds: 5));
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_refresh);
    _downloads?.dispose();
    final platform = _browser.platform;
    if (platform is WebKitWebViewController) {
      unawaited(
        webFiles
            .invokeMethod<void>('detach', {'id': platform.webViewIdentifier})
            .then<void>((_) {}, onError: (Object _, StackTrace _) {}),
      );
    }
    widget.onRetire?.call(_retire);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop:
        !widget.active ||
        (widget.onClose == null && (!_canGoBack || !widget.online)),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && widget.active) unawaited(_back());
    },
    child: Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _browser),
        if (_loading && widget.online)
          const Align(
            alignment: Alignment.topCenter,
            child: LinearProgressIndicator(),
          ),
        if (_failed && widget.online)
          Material(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('WebUI 页面加载失败'),
                  TextButton(onPressed: _refresh, child: const Text('重新加载')),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
