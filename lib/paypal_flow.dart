import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'data/repository.dart';
import 'l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Launches a PayPal Sandbox URL in the browser. Overridden in widget tests so
/// tests verify the approval flow without opening a real browser.
Future<bool> Function(Uri url) paypalUrlLauncher = (url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// Outcome of one verification check against the PayPal server function.
class PayPalVerifyOutcome<T> {
  const PayPalVerifyOutcome.completed(this.value) : pending = false, message = null;
  const PayPalVerifyOutcome.pending([this.message]) : value = null, pending = true;

  final T? value;
  final bool pending;
  final String? message;
}

/// Opens [approveUrl] in PayPal Sandbox and shows an accessible waiting sheet
/// until the server confirms approval or the user cancels.
///
/// On mobile, returning from the browser automatically triggers [onVerify].
/// On desktop / web (or if auto-return did not fire), tapping the primary
/// button completes verification cleanly.
Future<T?> runPayPalApproval<T>(
  BuildContext context, {
  required Uri approveUrl,
  required String title,
  required String summary,
  required String referenceLabel,
  required String referenceId,
  required String confirmLabel,
  required Future<PayPalVerifyOutcome<T>> Function() onVerify,
}) => showModalBottomSheet<T>(
  context: context,
  isDismissible: false,
  enableDrag: false,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => PayPalApprovalSheet<T>(
    approveUrl: approveUrl,
    title: title,
    summary: summary,
    referenceLabel: referenceLabel,
    referenceId: referenceId,
    confirmLabel: confirmLabel,
    onVerify: onVerify,
  ),
);

class PayPalApprovalSheet<T> extends StatefulWidget {
  const PayPalApprovalSheet({
    super.key,
    required this.approveUrl,
    required this.title,
    required this.summary,
    required this.referenceLabel,
    required this.referenceId,
    required this.confirmLabel,
    required this.onVerify,
  });

  final Uri approveUrl;
  final String title;
  final String summary;
  final String referenceLabel;
  final String referenceId;
  final String confirmLabel;
  final Future<PayPalVerifyOutcome<T>> Function() onVerify;

  @override
  State<PayPalApprovalSheet<T>> createState() => _PayPalApprovalSheetState<T>();
}

class _PayPalApprovalSheetState<T> extends State<PayPalApprovalSheet<T>> with WidgetsBindingObserver {
  bool _verifying = false;
  bool _launched = false;
  String? _statusMessage;
  Tone _statusTone = Tone.info;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _openPayPal());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When Android switches back from the PayPal browser tab (via deep link or
    // manually), check automatically so the user does not need an extra tap.
    if (state == AppLifecycleState.resumed && _launched && !_verifying) {
      _verify(automatic: true);
    }
  }

  Future<void> _openPayPal() async {
    var opened = false;
    try {
      opened = await paypalUrlLauncher(widget.approveUrl);
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    setState(() {
      _launched = opened;
      if (!opened) {
        _statusTone = Tone.warning;
        _statusMessage = 'Your browser did not open automatically. Tap "Open PayPal Sandbox" below.';
      }
    });
  }

  Future<void> _verify({bool automatic = false}) async {
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _statusMessage = null;
    });
    try {
      final outcome = await widget.onVerify();
      if (!mounted) return;
      if (!outcome.pending && outcome.value != null) {
        Navigator.of(context).pop(outcome.value);
        return;
      }
      setState(() {
        _verifying = false;
        _statusTone = Tone.warning;
        _statusMessage =
            outcome.message ??
            (automatic
                ? 'Still waiting for PayPal approval. Tap "Open PayPal Sandbox" to finish, or tap the button below once done.'
                : 'PayPal has not received your approval yet. Complete it in PayPal Sandbox, then try again.');
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusTone = Tone.danger;
        _statusMessage = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _statusTone = Tone.danger;
        _statusMessage = 'Could not verify with PayPal right now. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: Text(widget.title, style: t.textTheme.titleLarge)),
                    IconButton(
                      tooltip: context.tr('Cancel', 'Batal'),
                      onPressed: _verifying ? null : () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const NoticeBar(
                  text: 'PayPal Sandbox mode. Log in with your PayPal Sandbox Personal (buyer) account — no real money is charged.',
                  tone: Tone.warning,
                  icon: Icons.shield,
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(widget.summary, style: t.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        KeyValueRow(widget.referenceLabel, widget.referenceId),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr(
                    '1. Finish approving in the PayPal Sandbox browser tab.\n'
                        '2. Return to TrustFlow and tap the button below so the server verifies and confirms it.',
                    '1. Selesaikan pengesahan di pelayar PayPal Sandbox.\n'
                        '2. Kembali ke TrustFlow dan tekan butang di bawah supaya pelayan mengesahkan bayaran.',
                  ),
                  style: t.textTheme.bodyMedium,
                ),
                if (_statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: NoticeBar(
                      text: _statusMessage!,
                      tone: _statusTone,
                      icon: _statusTone == Tone.danger ? Icons.error_outline : Icons.hourglass_top,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: kPayPalYellow,
                    foregroundColor: Colors.black,
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _verifying ? null : () => _verify(),
                  icon: _verifying
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Icon(Icons.verified),
                  label: Text(
                    _verifying
                        ? context.tr('Verifying with PayPal…', 'Mengesahkan dengan PayPal…')
                        : widget.confirmLabel,
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _verifying ? null : _openPayPal,
                  icon: const Icon(Icons.open_in_new),
                  label: Text(context.tr('Open PayPal Sandbox', 'Buka PayPal Sandbox')),
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: _verifying ? null : () => Navigator.of(context).pop(),
                  child: Text(context.tr('Cancel', 'Batal')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
