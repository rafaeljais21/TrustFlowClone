import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/repository.dart';
import '../l10n.dart';
import '../models.dart';
import '../pdf_documents.dart';
import '../services.dart';
import '../state/app_cubit.dart';
import '../state/shop_cubit.dart';
import '../theme.dart';
import '../trust.dart';
import '../widgets.dart';
import 'ai_check.dart';
import 'documents.dart';
import 'qr_scanner.dart';

void openOrder(BuildContext context, String orderId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => OrderDetailScreen(orderId: orderId)));

/// One order and its Trust Trail: every checkpoint, what proves it, and the
/// one thing the signed-in person should do next.
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  Widget build(BuildContext context) {
    final order = context.select<ShopCubit, ShopOrder?>(
      (c) => c.state.orders.where((o) => o.id == orderId).firstOrNull,
    );
    final incidents = context.select<ShopCubit, List<Incident>>((c) => c.state.incidents);
    final owner = context.select<AppCubit, bool>((c) => c.state.role == Role.owner);
    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: Text('#$orderId')),
        body: const LoadingView(),
      );
    }
    final trail = trustTrail(order, incidents: incidents);
    final orderIncidents = incidentsFor(order, incidents);

    return Scaffold(
      appBar: AppBar(title: Text('${context.tr('Order', 'Pesanan')} #${order.id}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              _Header(order: order, trail: trail, owner: owner),
              const SizedBox(height: 12),
              if (owner) _OwnerNext(order: order, incidents: incidents) else _CustomerNext(order: order),
              const SizedBox(height: 20),
              Text(context.tr('Trust trail', 'Jejak amanah'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                context.tr(
                  'Every step of this order, and what proves it.',
                  'Setiap langkah pesanan ini, dan buktinya.',
                ),
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < trail.length; i++) TrailTile(checkpoint: trail[i], last: i == trail.length - 1),
              if (owner && orderIncidents.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final inc in orderIncidents)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: NoticeBar(text: '${inc.title}: ${inc.detail}', tone: Tone.danger, icon: Icons.flag),
                  ),
              ],
              const SizedBox(height: 20),
              Text(context.tr('Documents', 'Dokumen'), style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              _DocTile(order: order, type: DocType.quotation, icon: Icons.request_quote_outlined),
              _DocTile(order: order, type: DocType.invoice, icon: Icons.description_outlined),
              _DocTile(order: order, type: DocType.receipt, icon: Icons.receipt_long_outlined),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.order, required this.trail, required this.owner});

  final ShopOrder order;
  final List<Checkpoint> trail;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final done = checkpointsDone(trail);
    final flagged = trail.any((c) => c.state == CheckpointState.flagged);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(order.title, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    owner ? order.customer : order.shop,
                    style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 8),
                Text(rm(order.total), style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  flagged ? Icons.gpp_maybe : Icons.verified_user,
                  size: 20,
                  color: flagged ? toneColors(context, Tone.danger).fg : t.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    flagged
                        ? context.tr('A checkpoint was flagged', 'Satu langkah ditanda')
                        : '$done ${context.tr('of', 'daripada')} ${trail.length} ${context.tr('checkpoints verified', 'langkah disahkan')}',
                    style: t.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: done / trail.length,
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: flagged ? toneColors(context, Tone.danger).fg : null,
              semanticsLabel: 'Checkpoints verified',
              semanticsValue: '${(done / trail.length * 100).round()}',
            ),
          ],
        ),
      ),
    );
  }
}

/// One checkpoint on the vertical Trust Trail.
class TrailTile extends StatelessWidget {
  const TrailTile({super.key, required this.checkpoint, required this.last});

  final Checkpoint checkpoint;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    final c = checkpoint;
    final (Color bg, Color fg, IconData icon) = switch (c.state) {
      CheckpointState.done => (s.primary, s.onPrimary, Icons.check),
      CheckpointState.current => (s.primaryContainer, s.onPrimaryContainer, c.icon),
      CheckpointState.waiting => (s.surfaceContainerHighest, s.onSurfaceVariant, c.icon),
      CheckpointState.flagged => (
        toneColors(context, Tone.danger).bg,
        toneColors(context, Tone.danger).fg,
        Icons.priority_high,
      ),
    };
    final status = switch (c.state) {
      CheckpointState.done => 'done',
      CheckpointState.current => 'in progress',
      CheckpointState.waiting => 'not yet',
      CheckpointState.flagged => 'flagged',
    };
    return Semantics(
      label: '${c.title}, $status. ${c.detail}. ${c.proof}',
      excludeSemantics: true,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 40,
              child: Column(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                      border: c.state == CheckpointState.current ? Border.all(color: s.primary, width: 2) : null,
                    ),
                    child: Icon(icon, size: 20, color: fg),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        color: c.state == CheckpointState.done ? s.primary : s.outlineVariant,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: 6, bottom: last ? 0 : 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.title,
                      style: t.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.state == CheckpointState.waiting ? s.onSurfaceVariant : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(c.detail, style: t.textTheme.bodyMedium),
                    if (c.state != CheckpointState.waiting) ...[
                      const SizedBox(height: 4),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(Icons.shield_outlined, size: 14, color: s.onSurfaceVariant),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(c.proof, style: t.textTheme.bodySmall?.copyWith(color: s.onSurfaceVariant)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Highlighted card with the next step and its button.
class NextStepCard extends StatelessWidget {
  const NextStepCard({super.key, required this.step, required this.button, this.tone = Tone.info});

  final NextStep step;
  final Widget button;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final c = toneColors(context, tone);
    return Card(
      color: c.bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Next step',
              style: t.textTheme.labelMedium?.copyWith(color: c.fg, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              step.label,
              style: t.textTheme.titleLarge?.copyWith(color: c.fg, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(step.explanation, style: t.textTheme.bodyMedium?.copyWith(color: c.fg)),
            const SizedBox(height: 12),
            button,
          ],
        ),
      ),
    );
  }
}

class _CustomerNext extends StatelessWidget {
  const _CustomerNext({required this.order});

  final ShopOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final step = customerNextStep(o);
    final canPayOnline = !o.paid && o.paymentRef == null && o.stage != OrderStage.done;
    if (step == null) {
      if (canPayOnline) {
        return NextStepCard(
          step: NextStep(
            'Pay with PayPal',
            'Pay ${rm(o.total)} online now so your payment is verified and your e-receipt is issued automatically.',
          ),
          tone: Tone.warning,
          button: _PayOrderButton(order: o),
        );
      }
      return NoticeBar(
        text: o.stage == OrderStage.done
            ? 'Collected. Your e-receipt is below and carries a verification QR.'
            : 'Nothing to do. The shop is working on it, and this page updates live.',
        tone: o.stage == OrderStage.done ? Tone.success : Tone.neutral,
        icon: o.stage == OrderStage.done ? Icons.check_circle : Icons.hourglass_top,
      );
    }
    if (o.needsApproval) {
      return NextStepCard(
        step: step,
        button: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ActionBuilder(
              action: () => context.read<ShopCubit>().approveArtwork(o.id),
              done: 'Artwork approved. The shop will start printing.',
              builder: (context, onPressed) => FilledButton.icon(
                onPressed: onPressed,
                icon: const Icon(Icons.check_circle),
                label: const Text('Approve artwork'),
              ),
            ),
            if (canPayOnline) ...[const SizedBox(height: 8), _PayOrderButton(order: o)],
          ],
        ),
      );
    }
    return NextStepCard(
      step: step,
      tone: Tone.success,
      button: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (canPayOnline) ...[_PayOrderButton(order: o), const SizedBox(height: 8)],
          FilledButton.icon(
            onPressed: () => showPickupQr(context, o),
            icon: const Icon(Icons.qr_code_2),
            label: const Text('Show pickup QR'),
          ),
        ],
      ),
    );
  }
}

/// Full-screen-ish pickup QR the customer shows at the counter.
Future<void> showPickupQr(BuildContext context, ShopOrder o) => showDialog<void>(
  context: context,
  builder: (c) => AlertDialog(
    title: Text('Pickup QR · #${o.id}', textAlign: TextAlign.center),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          color: Colors.white,
          child: DocumentQr(data: pickupPayload(o), size: 200),
        ),
        const SizedBox(height: 12),
        Text(
          o.title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          o.paid
              ? 'Staff scan this to hand over your order.'
              : 'Pay ${rm(o.total)} at the counter first. Staff check the payment, then scan this.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
  ),
);

class _OwnerNext extends StatelessWidget {
  const _OwnerNext({required this.order, required this.incidents});

  final ShopOrder order;
  final List<Incident> incidents;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final step = ownerNextStep(o, incidents: incidents);
    if (step == null) {
      return NoticeBar(
        text: o.stage == OrderStage.done
            ? 'Handed over. Every checkpoint is on record.'
            : 'Waiting for the customer to approve the artwork.',
        tone: o.stage == OrderStage.done ? Tone.success : Tone.neutral,
        icon: o.stage == OrderStage.done ? Icons.check_circle : Icons.hourglass_top,
      );
    }
    final shop = context.read<ShopCubit>();
    final Widget button;
    var tone = Tone.info;
    if (step.label == 'Confirm online payment') {
      tone = Tone.warning;
      button = ActionBuilder(
        action: () => shop.markPaid(o.id),
        done: '#${o.id} payment confirmed. The e-receipt is issued.',
        builder: (context, onPressed) => FilledButton.icon(
          onPressed: onPressed,
          icon: const Icon(Icons.check_circle),
          label: const Text('It is in my PayPal, confirm'),
        ),
      );
    } else if (!o.paid && (o.stage == OrderStage.ready || step.label == 'Payment flagged')) {
      tone = step.label == 'Payment flagged' ? Tone.danger : Tone.warning;
      button = FilledButton.icon(
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => AiCheckScreen(initialOrderId: o.id))),
        icon: const Icon(Icons.auto_awesome),
        label: const Text('Check payment receipt'),
      );
    } else if (o.stage == OrderStage.ready) {
      tone = Tone.success;
      button = FilledButton.icon(
        onPressed: () => scanPickup(context, o),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Open scanner'),
      );
    } else {
      button = ActionBuilder(
        action: () => shop.advanceStage(o),
        done: '#${o.id} updated. The customer sees it now.',
        builder: (context, onPressed) =>
            FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.arrow_forward), label: Text(step.label)),
      );
    }
    return NextStepCard(step: step, button: button, tone: tone);
  }
}

class _PayOrderButton extends StatefulWidget {
  const _PayOrderButton({required this.order});

  final ShopOrder order;

  @override
  State<_PayOrderButton> createState() => _PayOrderButtonState();
}

class _PayOrderButtonState extends State<_PayOrderButton> {
  bool _busy = false;

  Future<void> _pay() async {
    setState(() => _busy = true);
    final shop = context.read<ShopCubit>();
    try {
      final result = await paymentService.payForExistingOrder(context: context, order: widget.order);
      if (!mounted) return;
      if (!result.success) {
        showSnack(
          context,
          result.cancelled
              ? 'PayPal checkout cancelled. Nothing was charged.'
              : 'PayPal payment did not go through. Nothing was charged.',
        );
        return;
      }
      if (result.order != null) {
        shop.acceptServerOrder(result.order!);
        showSnack(context, 'Payment confirmed (${result.reference}). Your e-receipt is ready.');
      } else {
        await shop.markPaid(widget.order.id);
        if (mounted) showSnack(context, 'Payment recorded (${result.reference}).');
      }
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not connect to PayPal. Nothing was charged.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(backgroundColor: kPayPalYellow, foregroundColor: Colors.black),
    onPressed: _busy ? null : _pay,
    icon: _busy
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
          )
        : const Icon(Icons.credit_card),
    label: Text(_busy ? 'Connecting to PayPal…' : 'Pay ${rm(widget.order.total)} with PayPal'),
  );
}

/// Staff scan the customer's pickup QR with the camera. Test codes (this
/// order's QR and another order's) are offered for the demo.
Future<void> scanPickup(BuildContext context, ShopOrder o) async {
  final shop = context.read<ShopCubit>();
  final other = shop.state.orders.where((x) => x.id != o.id).firstOrNull;
  final payload = await scanQr(
    context,
    title: 'Scan pickup QR',
    hint: "Point at the pickup QR on the customer's phone",
    testCodes: [
      TestCode('Pickup QR for #${o.id}', pickupPayload(o), subtitle: 'The customer collecting this job'),
      if (other != null)
        TestCode('Pickup QR for #${other.id}', pickupPayload(other), subtitle: 'Someone collecting a different job'),
    ],
  );
  if (payload == null || !context.mounted) return;
  if (!pickupMatches(payload, o)) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        icon: Icon(Icons.gpp_bad, color: toneColors(c, Tone.danger).fg, size: 40),
        title: const Text('Wrong pickup QR'),
        content: Text(
          'This QR is not for #${o.id}. Do not hand over this job. Ask the customer to open the right order.',
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
      ),
    );
    return;
  }
  await runAction(context, () => shop.advanceStage(o), done: 'QR matches. #${o.id} handed over.');
}

class _DocTile extends StatelessWidget {
  const _DocTile({required this.order, required this.type, required this.icon});

  final ShopOrder order;
  final DocType type;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final locked = type == DocType.receipt && !order.paid;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(icon),
        title: Text(type.title),
        subtitle: Text(locked ? 'Issued once payment is confirmed' : documentNumber(type, order)),
        trailing: Icon(locked ? Icons.lock_outline : Icons.chevron_right),
        enabled: !locked,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => DocumentsScreen(orderId: order.id, initialType: type),
          ),
        ),
      ),
    );
  }
}
