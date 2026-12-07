import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'data/repository.dart';

import 'models.dart';

enum Tone { success, warning, danger, info, neutral }

/// No movement when the phone's "Remove animations" setting is on.
Duration motionDuration(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : Duration(milliseconds: milliseconds);

/// Background and text colours for status chips, from the theme so they
/// work in light and dark mode. Every pair meets the 4.5:1 contrast target.
/// Green means verified or paid, amber means waiting, red means stop; "info"
/// is plain ink so colour keeps its meaning.
({Color bg, Color fg}) toneColors(BuildContext context, Tone tone) {
  final s = Theme.of(context).colorScheme;
  return switch (tone) {
    Tone.success => (bg: s.primaryContainer, fg: s.onPrimaryContainer),
    Tone.warning => (bg: s.secondaryContainer, fg: s.onSecondaryContainer),
    Tone.danger => (bg: s.errorContainer, fg: s.onErrorContainer),
    Tone.info => (bg: s.surfaceContainerHigh, fg: s.onSurface),
    Tone.neutral => (bg: s.surfaceContainerHighest, fg: s.onSurfaceVariant),
  };
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.label, required this.tone, this.icon});

  final String label;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(8)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: c.fg), const SizedBox(width: 4)],
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: c.fg, fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status chip for an order, matching the mockups.
StatusChip orderChip(ShopOrder o) {
  if (o.needsApproval) return const StatusChip(label: 'Needs approval', tone: Tone.danger);
  return switch (o.stage) {
    OrderStage.pending => const StatusChip(label: 'Pending', tone: Tone.neutral),
    OrderStage.artwork => const StatusChip(label: 'Artwork', tone: Tone.info),
    OrderStage.printing => const StatusChip(label: 'Printing', tone: Tone.warning),
    OrderStage.ready => const StatusChip(label: 'Ready', tone: Tone.success),
    OrderStage.done => const StatusChip(label: 'Done', tone: Tone.neutral),
  };
}

/// Pending → Artwork → Printing → Ready tracker.
class OrderStepper extends StatelessWidget {
  const OrderStepper({super.key, required this.stage});

  final OrderStage stage;
  static const _labels = ['Pending', 'Artwork', 'Printing', 'Ready'];

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final finished = stage.index >= OrderStage.ready.index;
    final current = stage.index.clamp(0, 3);
    // Line segment j joins step j-1 to step j; coloured once step j is reached.
    Widget line(int j) => Expanded(
      child: (j < 1 || j > 3)
          ? const SizedBox()
          : Container(height: 2, color: finished || j <= current ? s.primary : s.outlineVariant),
    );
    final children = <Widget>[];
    for (var i = 0; i < 4; i++) {
      final done = finished || i < current;
      final isCurrent = !finished && i == current;
      children.add(
        Expanded(
          child: Column(
            children: [
              SizedBox(
                height: 28,
                child: Row(
                  children: [
                    line(i),
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: done ? s.primary : (isCurrent ? s.primaryContainer : s.surfaceContainerHighest),
                        border: isCurrent ? Border.all(color: s.primary, width: 2) : null,
                      ),
                      child: done
                          ? Icon(Icons.check, size: 16, color: s.onPrimary)
                          : Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isCurrent ? s.onPrimaryContainer : s.onSurfaceVariant,
                              ),
                            ),
                    ),
                    line(i + 1),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                    color: s.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final label = finished ? 'all steps complete' : 'step ${current + 1} of 4, ${_labels[current]}';
    return Semantics(
      label: 'Order progress: $label',
      excludeSemantics: true,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 4),
              Text(
                message!,
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                textAlign: TextAlign.center,
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// Coloured full-width notice (e.g. "PayPal sandbox mode").
class NoticeBar extends StatelessWidget {
  const NoticeBar({super.key, required this.text, required this.tone, required this.icon});

  final String text;
  final Tone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(icon, size: 20, color: c.fg),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: c.fg, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}

/// Label on the left, value on the right.
class KeyValueRow extends StatelessWidget {
  const KeyValueRow(this.label, this.value, {super.key, this.bold = false, this.large = false});

  final String label;
  final String value;
  final bool bold;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final style = (large ? t.titleLarge : t.bodyLarge)?.copyWith(fontWeight: bold ? FontWeight.w700 : null);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: LayoutBuilder(
        // The value keeps its natural width but never takes more than 60%,
        // so long seller names wrap instead of pushing off screen.
        builder: (context, c) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(label, style: bold ? style : t.bodyLarge)),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: c.maxWidth * 0.6),
              child: Text(value, style: style, textAlign: TextAlign.end),
            ),
          ],
        ),
      ),
    );
  }
}

/// Scannable QR code on a white tile, so it also reads in dark mode.
class DocumentQr extends StatelessWidget {
  const DocumentQr({super.key, required this.data, this.size = 80});

  final String data;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Verification QR code',
    excludeSemantics: true,
    child: Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.all(4),
      child: QrImageView(data: data, size: size, padding: EdgeInsets.zero),
    ),
  );
}

class PillTab<T> {
  const PillTab(this.value, this.label, {this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Segmented switch from the mockups: grey track, selected tab is a blue pill.
class PillTabs<T> extends StatelessWidget {
  const PillTabs({super.key, required this.tabs, required this.selected, required this.onChanged});

  final List<PillTab<T>> tabs;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: s.surfaceContainerHigh, borderRadius: BorderRadius.circular(28)),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            for (final tab in tabs)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: tab.value == selected,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onChanged(tab.value),
                    child: AnimatedContainer(
                      duration: motionDuration(context, 200),
                      curve: Curves.easeOut,
                      constraints: const BoxConstraints(minHeight: 48),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: tab.value == selected ? s.primary : Colors.transparent,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: _PillLabel(tab: tab, active: tab.value == selected),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PillLabel extends StatelessWidget {
  const _PillLabel({required this.tab, required this.active});

  final PillTab<Object?> tab;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final color = active ? s.onPrimary : s.onSurfaceVariant;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (tab.icon != null) ...[Icon(tab.icon, size: 18, color: color), const SizedBox(width: 6)],
          Text(
            tab.label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Asks for one line of text. The dialog owns its controller, so it is not
/// disposed while the closing animation still uses it.
Future<String?> promptForText(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  String? prefix,
  String action = 'OK',
  TextInputType keyboardType = TextInputType.text,
  TextCapitalization capitalization = TextCapitalization.none,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PromptDialog(
      title: title,
      label: label,
      hint: hint,
      prefix: prefix,
      action: action,
      keyboardType: keyboardType,
      capitalization: capitalization,
    ),
  );
}

class _PromptDialog extends StatefulWidget {
  const _PromptDialog({
    required this.title,
    required this.label,
    required this.action,
    required this.keyboardType,
    required this.capitalization,
    this.hint,
    this.prefix,
  });

  final String title;
  final String label;
  final String? hint;
  final String? prefix;
  final String action;
  final TextInputType keyboardType;
  final TextCapitalization capitalization;

  @override
  State<_PromptDialog> createState() => _PromptDialogState();
}

class _PromptDialogState extends State<_PromptDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, _controller.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      keyboardType: widget.keyboardType,
      textCapitalization: widget.capitalization,
      decoration: InputDecoration(labelText: widget.label, hintText: widget.hint, prefixText: widget.prefix),
      onSubmitted: (_) => _submit(),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}

/// Runs a server action. Shows [done] when it works, or the reason it failed.
/// Returns whether it worked.
Future<bool> runAction(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) showSnack(context, done);
    return true;
  } on AppException catch (e) {
    if (context.mounted) showSnack(context, e.message);
  } catch (_) {
    if (context.mounted) showSnack(context, 'Something went wrong. Please try again.');
  }
  return false;
}

/// Builds a button that runs [action] and stays disabled until it finishes,
/// so a double tap cannot send the same request twice.
class ActionBuilder extends StatefulWidget {
  const ActionBuilder({super.key, required this.action, required this.builder, this.done});

  final Future<void> Function() action;
  final String? done;
  final Widget Function(BuildContext context, VoidCallback? onPressed) builder;

  @override
  State<ActionBuilder> createState() => _ActionBuilderState();
}

class _ActionBuilderState extends State<ActionBuilder> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await runAction(context, widget.action, done: widget.done);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _busy ? null : _run);
}

/// Spinner shown while the first data arrives from the server.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) => const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading'));
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action));
}
