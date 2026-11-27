import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 11: Vendor portal (deliveries tab).
class VendorPortalScreen extends StatelessWidget {
  const VendorPortalScreen({super.key});

  Future<void> _changeDetails(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Change payment details?'),
        content: const Text(
          'For safety, the shop owner must confirm a new bank account before paying it. Payments stay on the old account until then.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Send for confirmation')),
        ],
      ),
    );
    if ((ok ?? false) && context.mounted) {
      context.read<ShopCubit>().requestVendorDetailsChange();
      showSnack(context, 'Sent to the shop owner for confirmation.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shop = context.watch<ShopCubit>().state;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Vendor portal', 'Portal pembekal')),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications),
            onPressed: () => showSnack(context, 'No new notifications.'),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('Verified payment details', style: t.textTheme.titleMedium)),
                          shop.vendorDetailsPending
                              ? const StatusChip(label: 'Awaiting owner', tone: Tone.warning, icon: Icons.schedule)
                              : const StatusChip(label: 'Verified', tone: Tone.success, icon: Icons.verified_user),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('Paper Supplies Sdn Bhd', style: t.textTheme.bodyLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Bank account shown to the shop owner only after verification',
                        style: t.textTheme.bodySmall,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: shop.vendorDetailsPending ? null : () => _changeDetails(context),
                          child: const Text('Change payment details'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final d in shop.deliveries) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Delivery #${d.id}', style: t.textTheme.titleMedium),
                                  Text('${d.description} · ${d.date}', style: t.textTheme.bodySmall),
                                ],
                              ),
                            ),
                            d.confirmed
                                ? const StatusChip(label: 'Confirmed', tone: Tone.success)
                                : const StatusChip(label: 'To confirm', tone: Tone.warning),
                          ],
                        ),
                        if (!d.confirmed) ...[
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () {
                              context.read<ShopCubit>().confirmDelivery(d.id);
                              showSnack(context, 'Delivery #${d.id} confirmed.');
                            },
                            icon: const Icon(Icons.check_circle),
                            label: const Text('Confirm delivery'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Vendor invoices tab: e-invoices sent to the shop owner.
class VendorInvoicesScreen extends StatelessWidget {
  const VendorInvoicesScreen({super.key});

  Future<void> _newInvoice(BuildContext context) async {
    final ctrl = TextEditingController();
    final amount = await showDialog<double>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('New e-invoice'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Amount (RM)', prefixText: 'RM '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, double.tryParse(ctrl.text)), child: const Text('Send')),
        ],
      ),
    );
    ctrl.dispose();
    if (!context.mounted) return;
    if (amount == null || amount <= 0) {
      if (amount != null) showSnack(context, 'Enter an amount above zero.');
      return;
    }
    context.read<ShopCubit>().sendVendorInvoice(amount);
    showSnack(context, 'E-invoice for ${rm(amount)} sent to Kedai Cetak Maju.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final invoices = context.select<ShopCubit, List<VendorInvoice>>((c) => c.state.vendorInvoices);
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('E-invoices sent', 'E-invois dihantar'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newInvoice(context),
        icon: const Icon(Icons.add),
        label: const Text('New e-invoice'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
            children: [
              Card(
                child: Column(
                  children: [
                    for (final (i, inv) in invoices.indexed) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        title: Text(inv.id, style: t.textTheme.titleMedium),
                        subtitle: Text(rm(inv.amount)),
                        trailing: StatusChip(
                          label: inv.status,
                          tone: switch (inv.status) {
                            'Validated' => Tone.success,
                            'Paid' => Tone.info,
                            _ => Tone.neutral,
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
