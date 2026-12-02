import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';
import '../trust.dart';
import 'ai_check.dart';
import 'order_detail.dart';

/// Screen 2: Orders and tracking. Customers see their own orders and approve
/// artwork; the owner sees the whole queue and moves jobs along.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, this.ownerMode = false});

  final bool ownerMode;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  int _filter = 0; // 0 all, 1 active, 2 ready, 3 done
  bool _searching = false;
  String _query = '';

  bool _matches(ShopOrder o) {
    final byFilter = switch (_filter) {
      1 => o.isActive,
      2 => o.stage == OrderStage.ready,
      3 => o.stage == OrderStage.done,
      _ => true,
    };
    final q = _query.toLowerCase();
    final byQuery =
        q.isEmpty ||
        o.title.toLowerCase().contains(q) ||
        o.id.toLowerCase().contains(q) ||
        o.customer.toLowerCase().contains(q);
    return byFilter && byQuery;
  }

  @override
  Widget build(BuildContext context) {
    // The server only sends customers their own orders; the owner gets all.
    final allOrders = context.select<ShopCubit, List<ShopOrder>>((c) => c.state.orders);
    final loaded = context.select<ShopCubit, bool>((c) => c.state.ordersLoaded);
    final orders = allOrders.where(_matches).toList();
    final filters = [
      context.tr('All', 'Semua'),
      context.tr('Active', 'Aktif'),
      context.tr('Ready', 'Siap'),
      context.tr('Done', 'Selesai'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.tr('Search orders', 'Cari pesanan'),
                  border: InputBorder.none,
                ),
                onChanged: (v) => setState(() => _query = v),
              )
            : Text(
                widget.ownerMode
                    ? context.tr('Order queue', 'Barisan pesanan')
                    : context.tr('My orders', 'Pesanan saya'),
              ),
        actions: [
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search orders',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _query = '';
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 56,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              children: [
                for (var i = 0; i < filters.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(filters[i]),
                      selected: _filter == i,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = i),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: !loaded
                ? const LoadingView()
                : orders.isEmpty
                ? EmptyState(
                    icon: Icons.receipt_long,
                    title: context.tr('No orders here', 'Tiada pesanan'),
                    message: context.tr(
                      'Orders you place or quote will show up here.',
                      'Pesanan dan sebut harga anda akan dipaparkan di sini.',
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, c) {
                      // Two columns when there is room (landscape / tablet).
                      final cols = c.maxWidth >= 700 ? 2 : 1;
                      final itemWidth = (c.maxWidth - 32 - (cols - 1) * 12) / cols;
                      return SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        child: Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final o in orders)
                              SizedBox(
                                width: itemWidth,
                                child: OrderCard(order: o, ownerMode: widget.ownerMode),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, required this.ownerMode});

  final ShopOrder order;
  final bool ownerMode;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shop = context.read<ShopCubit>();
    final o = order;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openOrder(context, o.id),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(o.title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                        Text(
                          '${ownerMode ? o.customer : o.shop} · #${o.id}',
                          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: orderChip(o)),
                ],
              ),
              const SizedBox(height: 14),
              OrderStepper(stage: o.stage),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text(o.note, style: t.textTheme.bodyMedium)),
                  Text(rm(o.total), style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
              if (!ownerMode && o.needsApproval) ...[
                const SizedBox(height: 12),
                ActionBuilder(
                  action: () => shop.approveArtwork(o.id),
                  done: 'Artwork approved. The shop will start printing.',
                  builder: (context, onPressed) => FilledButton.tonalIcon(
                    onPressed: onPressed,
                    icon: const Icon(Icons.check_circle),
                    label: Text(context.tr('Approve artwork', 'Luluskan reka bentuk')),
                  ),
                ),
              ],
              if (ownerMode) ...[const SizedBox(height: 12), _OwnerAction(order: o)],
            ],
          ),
        ),
      ),
    );
  }
}

class _OwnerAction extends StatelessWidget {
  const _OwnerAction({required this.order});

  final ShopOrder order;

  @override
  Widget build(BuildContext context) {
    final shop = context.read<ShopCubit>();
    final o = order;
    if (o.needsApproval) {
      return const FilledButton.tonal(onPressed: null, child: Text('Waiting for customer to approve artwork'));
    }
    if (o.stage == OrderStage.done) return const SizedBox.shrink();
    if (o.stage == OrderStage.ready) {
      // Handover is the last checkpoint: payment first, then the pickup QR.
      return o.paid
          ? FilledButton.tonalIcon(
              onPressed: () => scanPickup(context, o),
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan pickup QR'),
            )
          : FilledButton.tonalIcon(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => AiCheckScreen(initialOrderId: o.id))),
              icon: const Icon(Icons.auto_awesome),
              label: const Text('Check payment'),
            );
    }
    final step = ownerNextStep(o);
    final next = OrderStage.values[o.stage.index + 1];
    return ActionBuilder(
      action: () => shop.advanceStage(o),
      done: '#${o.id} is now ${next.label}. The customer sees the update.',
      builder: (context, onPressed) => FilledButton.tonalIcon(
        onPressed: onPressed,
        icon: const Icon(Icons.arrow_forward),
        label: Text(step?.label ?? 'Move to ${next.label}'),
      ),
    );
  }
}
