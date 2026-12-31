import 'dart:async';
import 'dart:io';
import 'package:anime_tv/core/localization/teto_localizations.dart';

import 'package:anime_tv/core/platform/windows_desktop_bridge.dart';
import 'package:anime_tv/core/platform/windows_lifecycle.dart';
import 'package:anime_tv/features/catalog/domain/anime_trailer.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:webview_windows/webview_windows.dart';

/// Only catalog-validated provider IDs enter this document, never source URLs.
String desktopTrailerHtml(AnimeTrailer trailer) {
  final source = switch (trailer.provider) {
    AnimeTrailerProvider.youtube =>
      'https://www.youtube-nocookie.com/embed/${trailer.videoId}?playsinline=1&rel=0',
    AnimeTrailerProvider.dailymotion =>
      'https://www.dailymotion.com/embed/video/${trailer.videoId}',
  };
  return '''<!doctype html><html><head><meta charset="utf-8">
<meta name="referrer" content="strict-origin-when-cross-origin">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; frame-src https://www.youtube-nocookie.com https://www.dailymotion.com; base-uri 'none'; form-action 'none'">
<style>html,body{margin:0;height:100%;background:#000}iframe{width:100%;height:100%;border:0}</style>
</head><body><iframe title="Trailer" src="$source" allow="autoplay; fullscreen; encrypted-media; picture-in-picture" allowfullscreen></iframe></body></html>''';
}

class WindowsEmbeddedTrailer extends StatefulWidget {
  const WindowsEmbeddedTrailer({
    required this.title,
    required this.trailer,
    super.key,
  });
  final String title;
  final AnimeTrailer trailer;
  @override
  State<WindowsEmbeddedTrailer> createState() => _WindowsEmbeddedTrailerState();
}

class _WindowsEmbeddedTrailerState extends State<WindowsEmbeddedTrailer> {
  static Future<void>? _environment;
  final _controller = WebviewController();
  bool _ready = false;
  bool _initialized = false;
  bool _failed = false;
  bool _closing = false;
  bool _paused = false;
  String? _page;
  StreamSubscription<dynamic>? _events;
  VoidCallback? _removeLifecycle;

  Future<void> _close() async {
    if (!_initialized || _closing) return;
    _closing = true;
    try {
      await _controller.dispose();
    } catch (_) {
      /* Trailer teardown cannot block Back. */
    }
  }

  @override
  void initState() {
    super.initState();
    _removeLifecycle = WindowsLifecycle.instance.register(
      onClose: () async {
        await _close();
        return true;
      },
      onSuspend: _pause,
    );
    _events = WindowsDesktopBridge.events.listen((event) {
      if (event.method == 'windowHiddenToTray') unawaited(_pause());
    });
    unawaited(_open());
  }

  Future<void> _pause() async {
    if (!_ready || _closing) return;
    // Unload the provider frame rather than relying on TrySuspend (which may
    // refuse to suspend audible media). Restoring the app never autoplays it.
    try {
      await _controller.loadUrl('about:blank');
      if (mounted) {
        setState(() {
          _ready = false;
          _paused = true;
        });
      }
    } catch (_) {
      /* Provider shutdown must not block Windows sleep. */
    }
  }

  Future<void> _resume() async {
    if (_page == null || _closing) return;
    try {
      await _controller.loadUrl(_page!);
      if (mounted) {
        setState(() {
          _ready = true;
          _paused = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _paused = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _open() async {
    try {
      if (await WebviewController.getWebViewVersion() == null) {
        throw const FormatException('WebView2 unavailable');
      }
      final cache = await getApplicationCacheDirectory();
      final profile = Directory(p.join(cache.path, 'trailer-webview'));
      final pages = Directory(p.join(cache.path, 'trailer-pages'));
      await profile.create(recursive: true);
      await pages.create(recursive: true);
      final name =
          '${widget.trailer.provider.name}-${widget.trailer.videoId}.html';
      await File(
        p.join(pages.path, name),
      ).writeAsString(desktopTrailerHtml(widget.trailer));
      if (!mounted) return;
      await (_environment ??= WebviewController.initializeEnvironment(
        userDataPath: profile.path,
      ));
      if (!mounted) return;
      await _controller.initialize();
      _initialized = true;
      if (!mounted) {
        await _close();
        return;
      }
      await _controller.setPopupWindowPolicy(WebviewPopupWindowPolicy.deny);
      await _controller.addVirtualHostNameMapping(
        'tetotv-trailer.invalid',
        pages.path,
        WebviewHostResourceAccessKind.denyCors,
      );
      _page = 'https://tetotv-trailer.invalid/$name';
      await _controller.loadUrl(_page!);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _browser() async {
    try {
      if (!await WindowsDesktopBridge.openWebPage(widget.trailer.publicPage)) {
        throw const FormatException();
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: LocalizedText('Could not open your browser.'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _events?.cancel();
    _removeLifecycle?.call();
    unawaited(_close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      title: Text(widget.title),
      actions: [
        TextButton.icon(
          onPressed: _browser,
          icon: const Icon(Icons.open_in_new),
          label: const LocalizedText('Open in browser'),
        ),
      ],
    ),
    body: _ready
        ? Webview(
            _controller,
            permissionRequested: (_, _, _) async =>
                WebviewPermissionDecision.deny,
          )
        : Center(
            child: _paused
                ? FilledButton.icon(
                    onPressed: _resume,
                    icon: const Icon(Icons.play_arrow),
                    label: const LocalizedText('Resume trailer'),
                  )
                : _failed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const LocalizedText('Embedded trailer unavailable.'),
                      const SizedBox(height: 8),
                      const LocalizedText(
                        'Windows WebView2 and permission from the video provider are required.',
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _browser,
                        icon: const Icon(Icons.open_in_new),
                        label: const LocalizedText('Watch in browser'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
  );
}
