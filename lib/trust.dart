/// The Trust Trail: the checkpoints every order passes, and what proves each
/// one. This is the idea that ties TrustFlow together. Each role's home screen
/// is "the checkpoints waiting for me", and each order shows its whole trail.
library;

import 'package:flutter/material.dart';

import 'models.dart';
import 'pdf_documents.dart';

enum CheckpointState { done, current, waiting, flagged }

class Checkpoint {
  const Checkpoint({
    required this.title,
    required this.detail,
    required this.proof,
    required this.icon,
    required this.state,
  });

  final String title;

  /// What happened, or what has to happen.
  final String detail;

  /// Who or what vouches for this step.
  final String proof;
  final IconData icon;
  final CheckpointState state;
}

/// Payload of the pickup QR the customer shows at the counter.
String pickupPayload(ShopOrder o) => 'TRUSTFLOW-PICKUP|${o.id}|${o.total.toStringAsFixed(2)}';

/// True when [payload] is the pickup QR of [o].
bool pickupMatches(String payload, ShopOrder o) => payload == pickupPayload(o);

/// Incidents raised against this order (only the owner can see incidents).
List<Incident> incidentsFor(ShopOrder o, List<Incident> incidents) =>
    incidents.where((i) => i.orderId == o.id).toList();

/// The six checkpoints of [o], in order.
List<Checkpoint> trustTrail(ShopOrder o, {List<Incident> incidents = const []}) {
  final stage = o.stage.index;
  final flagged = incidentsFor(o, incidents).any((i) => i.kind == IncidentKind.receipt);

  // The stage checkpoints are sequential: the first unfinished one is current.
  CheckpointState stageState(bool done, bool isCurrent) =>
      done ? CheckpointState.done : (isCurrent ? CheckpointState.current : CheckpointState.waiting);

  final Checkpoint payment;
  if (o.paid && o.paymentRef != null) {
    payment = Checkpoint(
      title: 'Payment confirmed',
      detail: 'Paid ${rm(o.total)} online · ${o.paymentRef}',
      proof: 'Confirmed by the shop in its PayPal account, not taken from a screenshot',
      icon: Icons.verified,
      state: CheckpointState.done,
    );
  } else if (o.paymentRef != null) {
    payment = Checkpoint(
      title: 'Payment sent',
      detail: 'Paid ${rm(o.total)} online · ${o.paymentRef}',
      proof: 'The shop confirms the money arrived before it counts as paid',
      icon: Icons.hourglass_top,
      state: CheckpointState.current,
    );
  } else if (o.paid) {
    payment = Checkpoint(
      title: 'Payment confirmed',
      detail: 'Paid ${rm(o.total)} at the counter',
      proof: 'Receipt checked by AI, then confirmed by staff in the bank app',
      icon: Icons.verified,
      state: flagged ? CheckpointState.flagged : CheckpointState.done,
    );
  } else if (flagged) {
    payment = const Checkpoint(
      title: 'Payment flagged',
      detail: 'A receipt for this order looked high risk',
      proof: 'Saved to incidents. Only release after the bank app shows the money',
      icon: Icons.gpp_bad,
      state: CheckpointState.flagged,
    );
  } else {
    payment = Checkpoint(
      title: 'Payment',
      detail: 'Not paid yet · ${rm(o.total)}',
      proof: 'Pay online, or show your receipt at the counter for an AI check',
      icon: Icons.payments_outlined,
      state: o.stage == OrderStage.ready ? CheckpointState.current : CheckpointState.waiting,
    );
  }

  return [
    Checkpoint(
      title: 'Price locked',
      detail: '${rm(o.total)} on ${dmy(o.created)}',
      proof: 'Written quotation in the app, not a chat message',
      icon: Icons.request_quote_outlined,
      state: CheckpointState.done,
    ),
    payment,
    Checkpoint(
      title: 'Artwork approved',
      detail: o.needsApproval
          ? 'Proof sent. Printing starts once the customer approves it.'
          : stage > OrderStage.artwork.index
          ? 'Approved by the customer'
          : 'The shop prepares a proof for the customer',
      proof: 'Approved in the app by the customer, so nothing prints by mistake',
      icon: Icons.brush_outlined,
      state: stageState(stage > OrderStage.artwork.index, stage <= OrderStage.artwork.index),
    ),
    Checkpoint(
      title: 'Printed',
      detail: stage > OrderStage.printing.index ? 'Printing finished' : 'Printing after the artwork is approved',
      proof: 'Updated by the shop',
      icon: Icons.print_outlined,
      state: stageState(stage > OrderStage.printing.index, stage == OrderStage.printing.index),
    ),
    Checkpoint(
      title: 'Ready to collect',
      detail: stage >= OrderStage.ready.index ? 'Waiting at the counter' : 'You are told the moment it is ready',
      proof: 'Updated by the shop',
      icon: Icons.inventory_2_outlined,
      state: stageState(stage >= OrderStage.ready.index, false),
    ),
    Checkpoint(
      title: 'Handed over',
      detail: o.stage == OrderStage.done
          ? 'Collected by the customer'
          : 'The customer shows a pickup QR at the counter',
      proof: 'Pickup QR scanned by staff, so the right person gets the right job',
      icon: Icons.handshake_outlined,
      state: stageState(o.stage == OrderStage.done, o.stage == OrderStage.ready),
    ),
  ];
}

/// How many of the six checkpoints are complete.
int checkpointsDone(List<Checkpoint> trail) => trail.where((c) => c.state == CheckpointState.done).length;

/// One thing someone has to do next on an order.
class NextStep {
  const NextStep(this.label, this.explanation);

  final String label;
  final String explanation;
}

/// What the customer must do next, or null when it is the shop's turn.
NextStep? customerNextStep(ShopOrder o) {
  if (o.needsApproval) {
    return const NextStep('Approve artwork', 'Your proof is ready. Printing starts after you approve it.');
  }
  if (o.stage == OrderStage.ready) {
    return o.paid
        ? const NextStep('Show pickup QR', 'Your order is ready. Show this QR at the counter to collect it.')
        : NextStep(
            'Pay and collect',
            'Your order is ready. Pay ${rm(o.total)} at the counter, then show your pickup QR.',
          );
  }
  return null;
}

/// What the shop must do next, or null when it is the customer's turn or done.
NextStep? ownerNextStep(ShopOrder o, {List<Incident> incidents = const []}) {
  if (o.stage == OrderStage.done) return null;
  final flagged = incidentsFor(o, incidents).any((i) => i.kind == IncidentKind.receipt);
  if (!o.paid && flagged) {
    return const NextStep('Payment flagged', 'Do not release this order until your bank app shows the money.');
  }
  if (!o.paid && o.paymentRef != null) {
    return NextStep(
      'Confirm online payment',
      'The customer reports paying ${rm(o.total)} online (${o.paymentRef}). Check your PayPal account.',
    );
  }
  if (o.needsApproval) return null;
  return switch (o.stage) {
    OrderStage.pending => const NextStep('Send artwork proof', 'Prepare the proof and send it to the customer.'),
    OrderStage.printing => const NextStep('Mark as ready', 'Tell the customer the job can be collected.'),
    OrderStage.ready =>
      o.paid
          ? const NextStep('Scan pickup QR', 'Scan the customer\'s pickup QR to hand the job over.')
          : const NextStep('Check payment', 'Check the customer\'s receipt before handing the job over.'),
    _ => null,
  };
}

enum DocumentCheck { genuine, notPaid, altered, unknownOrder, notTrustFlow }

/// Checks a scanned e-receipt QR against the live order. The QR itself is
/// plain text, so it proves nothing on its own: the order in the database is
/// the truth, and the QR only says which order to look at.
({DocumentCheck result, ShopOrder? order}) checkDocumentQr(String payload, List<ShopOrder> orders) {
  final parts = payload.trim().split('|');
  if (parts.length != 4 || parts[0] != 'TRUSTFLOW') return (result: DocumentCheck.notTrustFlow, order: null);
  final order = orders.where((o) => o.id == parts[2]).firstOrNull;
  if (order == null) return (result: DocumentCheck.unknownOrder, order: null);
  final amount = double.tryParse(parts[3]);
  final numberOk = parts[1] == documentNumber(DocType.receipt, order);
  if (!numberOk || amount == null || (amount - order.total).abs() >= 0.005) {
    return (result: DocumentCheck.altered, order: order);
  }
  if (!order.paid) return (result: DocumentCheck.notPaid, order: order);
  return (result: DocumentCheck.genuine, order: order);
}
