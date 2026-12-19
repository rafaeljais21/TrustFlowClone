import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../data/repository.dart';
import '../theme.dart';
import '../widgets.dart';

class PayPalApprovalResult {
  const PayPalApprovalResult({required this.approved, this.paypalOrderId = '', this.capturedData});

  final bool approved;
  final String paypalOrderId;

  /// Populated when the external-browser confirmation button already ran capture.
  final Map<String, dynamic>? capturedData;
}

/// Overridable URL launcher for widget tests.
Future<bool> Function(Uri url) paypalExternalLauncher =
    (url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// In-app PayPal Sandbox approval screen.
///
/// On Android and iOS, loads PayPal inside a WebView and intercepts
/// [returnUrl] / [cancelUrl] directly without needing a custom domain. On
/// desktop / web (or if the user chooses "Open in browser"), launches the
/// system browser and shows a two-step confirmation view.
class PayPalWebViewScreen extends StatefulWidget {
  const PayPalWebViewScreen({
    super.key,
    required this.approveUrl,
    required this.returnUrl,
    required this.cancelUrl,
    this.paypalOrderId = '',
    this.title = 'PayPal Checkout',
    this.onConfirmCapture,
  });

  final String approveUrl;
  final String returnUrl;
  final String cancelUrl;
  final String paypalOrderId;
  final String title;

  /// Optional capture callback used in external-browser mode so unapproved
  /// checkouts show a calm inline notice instead of closing the screen.
  final Future<Map<String, dynamic>?> Function(String paypalOrderId)? onConfirmCapture;

  @override
  State<PayPalWebViewScreen> createState() => _PayPalWebViewScreenState();
}

class _PayPalWebViewScreenState extends State<PayPalWebViewScreen> {
  static bool get _isTest => !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  static bool get _supportsEmbeddedWebView =>
      !kIsWeb &&
      !_isTest &&
      (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  WebViewController? _controller;
  double _progress = 0;
  bool _finished = false;
  bool _browserMode = false;
  bool _verifying = false;
  String? _loadError;
  String? _browserMessage;
  Tone _browserTone = Tone.info;

  @override
  void initState() {
    super.initState();
    if (_isTest) return;
    if (_supportsEmbeddedWebView) {
      _initWebView();
    } else {
      _browserMode = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _launchBrowser());
    }
  }

  void _initWebView() {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p / 100.0);
          },
          onWebResourceError: (err) {
            if (err.isForMainFrame == true && mounted && !_finished && !_browserMode) {
              setState(() => _loadError = 'Could not load PayPal (${err.description}). Check your connection.');
            }
          },
          onPageStarted: _checkRedirectUrl,
          onNavigationRequest: (req) {
            if (_checkRedirectUrl(req.url)) {
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(widget.approveUrl));
    _controller = controller;
  }

  bool _checkRedirectUrl(String url) {
    if (_finished || _browserMode) return false;
    if (url.startsWith(widget.returnUrl)) {
      final token = Uri.tryParse(url)?.queryParameters['token'] ?? widget.paypalOrderId;
      _complete(PayPalApprovalResult(approved: token.isNotEmpty, paypalOrderId: token));
      return true;
    }
    if (url.startsWith(widget.cancelUrl)) {
      _complete(const PayPalApprovalResult(approved: false));
      return true;
    }
    return false;
  }

  Future<void> _launchBrowser() async {
    var opened = false;
    try {
      opened = await paypalExternalLauncher(Uri.parse(widget.approveUrl));
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    if (!opened) {
      setState(() {
        _browserTone = Tone.warning;
        _browserMessage = 'Could not open your browser automatically. Tap "Open PayPal in browser" below.';
      });
    }
  }

  void _switchToBrowserMode() {
    setState(() {
      _browserMode = true;
      _loadError = null;
      _browserMessage = null;
    });
    _launchBrowser();
  }

  Future<void> _confirmFromBrowser() async {
    if (_verifying) return;
    final callback = widget.onConfirmCapture;
    if (callback == null) {
      _complete(PayPalApprovalResult(approved: true, paypalOrderId: widget.paypalOrderId));
      return;
    }
    setState(() {
      _verifying = true;
      _browserMessage = null;
    });
    try {
      final captured = await callback(widget.paypalOrderId);
      if (!mounted) return;
      if (captured == null) {
        setState(() {
          _verifying = false;
          _browserTone = Tone.warning;
          _browserMessage = 'PayPal has not received your approval yet. Finish paying in the browser, then try again.';
        });
        return;
      }
      _complete(PayPalApprovalResult(approved: true, paypalOrderId: widget.paypalOrderId, capturedData: captured));
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _browserTone = Tone.danger;
        _browserMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _browserTone = Tone.danger;
        _browserMessage = 'Could not confirm with PayPal right now. Please try again.';
      });
    }
  }

  void _complete(PayPalApprovalResult result) {
    if (_finished || !mounted) return;
    _finished = true;
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_verifying) _complete(const PayPalApprovalResult(approved: false));
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Cancel payment',
            icon: const Icon(Icons.close),
            onPressed: _verifying ? null : () => _complete(const PayPalApprovalResult(approved: false)),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: t.textTheme.titleMedium),
              Text('Secured by PayPal', style: t.textTheme.bodySmall),
            ],
          ),
          actions: [
            if (!_browserMode && _controller != null)
              IconButton(
                tooltip: 'Open in browser',
                icon: const Icon(Icons.open_in_browser),
                onPressed: _switchToBrowserMode,
              ),
          ],
          bottom: !_browserMode && _controller != null && _progress < 1 && _loadError == null
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(value: _progress == 0 ? null : _progress, minHeight: 3),
                )
              : null,
        ),
        body: _browserMode
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      const NoticeBar(
                        text: 'PayPal Sandbox mode. Sign in with your Sandbox Personal (buyer) account — no real money is charged.',
                        tone: Tone.warning,
                        icon: Icons.shield,
                      ),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('Finish checkout in your browser', style: t.textTheme.titleMedium),
                              const SizedBox(height: 8),
                              Text(
                                '1. Approve the payment on the PayPal Sandbox page.\n'
                                '2. Come back here and tap "I\'ve completed payment" so TrustFlow verifies and confirms it.',
                                style: t.textTheme.bodyMedium,
                              ),
                              if (_browserMessage != null) ...[
                                const SizedBox(height: 12),
                                NoticeBar(
                                  text: _browserMessage!,
                                  tone: _browserTone,
                                  icon: _browserTone == Tone.danger ? Icons.error_outline : Icons.hourglass_top,
                                ),
                              ],
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: kPayPalYellow,
                                  foregroundColor: Colors.black,
                                ),
                                onPressed: _verifying ? null : _confirmFromBrowser,
                                icon: _verifying
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                                      )
                                    : const Icon(Icons.verified),
                                label: Text(_verifying ? 'Verifying with PayPal…' : 'I\'ve completed payment'),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: _verifying ? null : _launchBrowser,
                                icon: const Icon(Icons.open_in_new),
                                label: const Text('Open PayPal in browser'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : _loadError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.wifi_off, size: 48, color: t.colorScheme.error),
                      const SizedBox(height: 12),
                      Text(_loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () {
                          setState(() => _loadError = null);
                          _controller?.loadRequest(Uri.parse(widget.approveUrl));
                        },
                        child: const Text('Try again'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _switchToBrowserMode,
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Open in browser instead'),
                      ),
                    ],
                  ),
                ),
              )
            : _controller != null
            ? WebViewWidget(controller: _controller!)
            : const Center(child: Text('PayPal checkout preview')),
      ),
    );
  }
}
