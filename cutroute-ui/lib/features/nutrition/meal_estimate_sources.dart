import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

typedef ExternalUrlOpener = Future<bool> Function(Uri uri);
typedef SearchSuggestionsBuilder = Widget Function(String html);

/// Parses [rawUrl] only when it is an `https:` URL with a non-empty host.
/// Does not rewrite the URL.
Uri? parseHttpsUri(String rawUrl) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null ||
      !uri.hasScheme ||
      uri.scheme.toLowerCase() != 'https' ||
      uri.host.isEmpty) {
    return null;
  }
  return uri;
}

/// Default external browser opener using `url_launcher`.
Future<bool> defaultExternalUrlOpener(Uri uri) async {
  if (uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
    return false;
  }
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Failed to open external URL: ${e.runtimeType}');
    return false;
  }
}

final externalUrlOpenerProvider = Provider<ExternalUrlOpener>(
  (ref) => defaultExternalUrlOpener,
);

/// Opens an `https:` source URL via [externalUrlOpenerProvider], showing a
/// snack bar if the URL is rejected or opening fails.
Future<void> openHttpsSourceLink(
  BuildContext context,
  WidgetRef ref,
  String rawUrl,
) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final opener = ref.read(externalUrlOpenerProvider);
  await _openHttpsWithMessenger(messenger, opener, rawUrl);
}

Future<void> _openHttpsWithMessenger(
  ScaffoldMessengerState? messenger,
  ExternalUrlOpener opener,
  String rawUrl,
) async {
  final uri = parseHttpsUri(rawUrl);
  var opened = false;
  if (uri != null) {
    try {
      opened = await opener(uri);
    } catch (e) {
      debugPrint('External URL opener failed: ${e.runtimeType}');
      opened = false;
    }
  }
  if (!opened) {
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      const SnackBar(content: Text("Couldn't open that link.")),
    );
  }
}

enum SuggestionsNavigationAction {
  /// Allow the initial local HTML document load (`about:blank` or `data:`).
  allowLocal,

  /// Open an `https:` URL externally and prevent loading inside the WebView.
  openExternal,

  /// Block any other URL or scheme.
  prevent,
}

/// Pure navigation policy for the Google Search suggestions WebView.
SuggestionsNavigationAction decideSuggestionsNavigation(
  String rawUrl, {
  bool isMainFrame = true,
}) {
  final uri = Uri.tryParse(rawUrl);
  if (uri == null || !uri.hasScheme) {
    return SuggestionsNavigationAction.prevent;
  }
  final scheme = uri.scheme.toLowerCase();
  if (scheme == 'about') {
    if (isMainFrame && uri.path.toLowerCase() == 'blank') {
      return SuggestionsNavigationAction.allowLocal;
    }
    return SuggestionsNavigationAction.prevent;
  }
  if (scheme == 'data') {
    return isMainFrame
        ? SuggestionsNavigationAction.allowLocal
        : SuggestionsNavigationAction.prevent;
  }
  if (scheme == 'https' && uri.host.isNotEmpty) {
    return SuggestionsNavigationAction.openExternal;
  }
  return SuggestionsNavigationAction.prevent;
}

bool isSearchSuggestionsPlatformSupported(
  TargetPlatform platform, {
  required bool isWeb,
}) {
  if (isWeb) return false;
  return platform == TargetPlatform.android || platform == TargetPlatform.iOS;
}

/// Returns a widget builder for unmodified Google Search suggestions HTML on
/// Android and iOS, or null on unsupported platforms (web and desktop).
final searchSuggestionsBuilderProvider = Provider<SearchSuggestionsBuilder?>((
  ref,
) {
  if (!isSearchSuggestionsPlatformSupported(
    defaultTargetPlatform,
    isWeb: kIsWeb,
  )) {
    return null;
  }
  return (html) => SearchSuggestionsWebView(key: ValueKey(html), html: html);
});

class SearchSuggestionsWebView extends ConsumerStatefulWidget {
  final String html;

  const SearchSuggestionsWebView({super.key, required this.html});

  @override
  ConsumerState<SearchSuggestionsWebView> createState() =>
      _SearchSuggestionsWebViewState();
}

class _SearchSuggestionsWebViewState
    extends ConsumerState<SearchSuggestionsWebView> {
  static final Set<Factory<OneSequenceGestureRecognizer>> _gestureRecognizers =
      <Factory<OneSequenceGestureRecognizer>>{
        Factory<HorizontalDragGestureRecognizer>(
          () => HorizontalDragGestureRecognizer(),
        ),
      };

  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.disabled)
      ..setBackgroundColor(Colors.transparent)
      ..setNavigationDelegate(
        NavigationDelegate(onNavigationRequest: _handleNavigationRequest),
      )
      ..loadHtmlString(widget.html);
  }

  @override
  void didUpdateWidget(covariant SearchSuggestionsWebView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      unawaited(_controller.loadHtmlString(widget.html));
    }
  }

  NavigationDecision _handleNavigationRequest(NavigationRequest request) {
    final action = decideSuggestionsNavigation(
      request.url,
      isMainFrame: request.isMainFrame,
    );
    switch (action) {
      case SuggestionsNavigationAction.allowLocal:
        return NavigationDecision.navigate;
      case SuggestionsNavigationAction.openExternal:
        if (mounted) {
          final messenger = ScaffoldMessenger.maybeOf(context);
          final opener = ref.read(externalUrlOpenerProvider);
          unawaited(_openHttpsWithMessenger(messenger, opener, request.url));
        }
        return NavigationDecision.prevent;
      case SuggestionsNavigationAction.prevent:
        return NavigationDecision.prevent;
    }
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.textScalerOf(context).scale(80.0);
    return Semantics(
      container: true,
      label: 'Google Search suggestions',
      child: SizedBox(
        height: height,
        child: WebViewWidget(
          controller: _controller,
          gestureRecognizers: _gestureRecognizers,
        ),
      ),
    );
  }
}
