import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../brand.dart';
import '../l10n.dart';
import '../models.dart';
import '../state/app_cubit.dart';
import '../state/shop_cubit.dart';
import '../trust.dart';
import '../widgets.dart';
import 'ai_check.dart';
import 'dashboard.dart';
import 'order_detail.dart';
import 'verify_shop.dart';

String _firstName(String name) => name.split(' ').where((p) => p.isNotEmpty).firstOrNull ?? '';

String _greeting(BuildContext context) {
  final h = DateTime.now().hour;
  return h < 12
      ? context.tr('Good morning', 'Selamat pagi')
      : h < 18
      ? context.tr('Good afternoon', 'Selamat petang')
      : context.tr('Good evening', 'Selamat malam');
}

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _monthNames = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

String _today() {
  final d = DateTime.now();
  return '${_weekdays[d.weekday - 1]}, ${d.day} ${_monthNames[d.month - 1]}';
}

/// Shared page frame for the two home screens.
class _HomeFrame extends StatelessWidget {
  const _HomeFrame({required this.title, required this.subtitle, required this.children});

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final loaded = context.select<ShopCubit, bool>((c) => c.state.loaded);
    return Scaffold(
      body: SafeArea(
        child: !loaded
            ? const LoadingView()
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                    children: [
                      Row(
                        children: [
                          const TrustMark(size: 22),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _today(),
                              style: t.textTheme.labelLarge?.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(title, style: t.textTheme.headlineMedium),
                      const SizedBox(height: 4),
                      Text(subtitle, style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 20),
                      ...children,
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.count});

  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Row(
        children: [
          Flexible(child: Text(text, style: t.textTheme.titleLarge)),
          if (count != null && count! > 0) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: t.colorScheme.onSurface, borderRadius: BorderRadius.circular(6)),
              child: Text(
                '$count',
                style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.surface, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Rows in one card with hairlines between them, like a ledger page.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const Divider(height: 1), children[i]],
      ],
    ),
  );
}

/// A "this needs you" row: what, why, and what to do. The stripe on the left
/// carries the status colour so the row itself can stay ink on paper.
class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
    this.tone = Tone.info,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    final stripe = switch (tone) {
      Tone.danger => s.error,
      Tone.warning => s.secondary,
      Tone.success => s.primary,
      _ => s.outline,
    };
    final actionColor = switch (tone) {
      Tone.danger => s.error,
      Tone.success => s.primary,
      _ => s.onSurface,
    };
    return InkWell(
      onTap: onTap,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: stripe),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(icon, size: 22, color: s.onSurfaceVariant),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: t.textTheme.titleMedium),
                          const SizedBox(height: 2),
                          Text(subtitle, style: t.textTheme.bodyMedium?.copyWith(color: s.onSurfaceVariant)),
                          const SizedBox(height: 8),
                          Text(
                            '$action  →',
                            style: t.textTheme.labelLarge?.copyWith(color: actionColor, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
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

class _AllClear extends StatelessWidget {
  const _AllClear(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: NoticeBar(text: text, tone: Tone.success, icon: Icons.check_circle),
  );
}

/// Compact row for an order that is moving along without anyone's help.
class _ProgressTile extends StatelessWidget {
  const _ProgressTile({required this.order, required this.owner});

  final ShopOrder order;
  final bool owner;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final trail = trustTrail(order);
    final done = checkpointsDone(trail);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openOrder(context, order.id),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(order.title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 8),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 130), child: orderChip(order)),
                ],
              ),
              Text(
                '${owner ? order.customer : order.note} · #${order.id}',
                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: done / trail.length,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                      semanticsLabel: 'Checkpoints verified',
                      semanticsValue: '${(done / trail.length * 100).round()}',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('$done/${trail.length} ${context.tr('verified', 'disahkan')}', style: t.textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Customer -------------------------------------------------------------------

/// Customer home: is the shop genuine, what needs me, and how my jobs are going.
class CustomerHomeScreen extends StatelessWidget {
  const CustomerHomeScreen({super.key, required this.onStartOrder, required this.onSeeOrders});

  final VoidCallback onStartOrder;
  final VoidCallback onSeeOrders;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final name = context.select<AppCubit, String>((c) => c.state.name);
    final orders = context.select<ShopCubit, List<ShopOrder>>((c) => c.state.orders);
    final needsMe = orders.where((o) => customerNextStep(o) != null).toList();
    final moving = orders.where((o) => o.stage != OrderStage.done && customerNextStep(o) == null).toList();

    return _HomeFrame(
      title: '${_greeting(context)}, ${_firstName(name)}',
      subtitle: context.tr(
        'Your printing jobs, checked at every step.',
        'Kerja cetakan anda, disemak di setiap langkah.',
      ),
      children: [
        // The shop you are dealing with, and how to be sure it is really them.
        Card(
          color: t.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.verified, color: t.colorScheme.onPrimaryContainer),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        kShop.name,
                        style: t.textTheme.titleMedium?.copyWith(
                          color: t.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${context.tr('Registered shop', 'Kedai berdaftar')} · ${kShop.area}',
                  style: TextStyle(color: t.colorScheme.onPrimaryContainer),
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr(
                    'Paying at the counter? Scan its QR first. TrustFlow tells you if the sticker was swapped.',
                    'Bayar di kaunter? Imbas QR dahulu. TrustFlow memberitahu jika pelekat telah ditukar.',
                  ),
                  style: TextStyle(color: t.colorScheme.onPrimaryContainer),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: onStartOrder,
                        icon: const Icon(Icons.add),
                        label: Text(context.tr('New order', 'Pesanan baru')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            Navigator.of(context)
                                .push(MaterialPageRoute<void>(builder: (_) => const VerifyShopScreen())),
                        icon: const Icon(Icons.qr_code_scanner),
                        label: Text(context.tr('Check QR', 'Semak QR')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _SectionTitle(context.tr('Needs you', 'Perlu tindakan anda'), count: needsMe.length),
        if (needsMe.isEmpty)
          _AllClear(context.tr('Nothing needs you right now.', 'Tiada apa yang perlu anda buat sekarang.'))
        else
          _Group(
            children: [
              for (final o in needsMe)
                _ActionCard(
                  icon: o.needsApproval ? Icons.brush_outlined : Icons.qr_code_2,
                  tone: o.needsApproval ? Tone.warning : Tone.success,
                  title: o.title,
                  subtitle: customerNextStep(o)!.explanation,
                  action: customerNextStep(o)!.label,
                  onTap: () => o.needsApproval ? openOrder(context, o.id) : showPickupQr(context, o),
                ),
            ],
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _SectionTitle(context.tr('In progress', 'Sedang berjalan'))),
            TextButton(onPressed: onSeeOrders, child: Text(context.tr('All orders', 'Semua pesanan'))),
          ],
        ),
        if (moving.isEmpty)
          Text(
            context.tr('No jobs in progress. Start one with New order.', 'Tiada kerja sedang berjalan.'),
            style: t.textTheme.bodyMedium,
          )
        else
          for (final o in moving) _ProgressTile(order: o, owner: false),
      ],
    );
  }
}

// Owner ----------------------------------------------------------------------

/// Owner home: counter tools, everything waiting for the shop, and today's numbers.
class OwnerTodayScreen extends StatelessWidget {
  const OwnerTodayScreen({super.key, required this.onSeeOrders, required this.onSeeProducts});

  final VoidCallback onSeeOrders;
  final VoidCallback onSeeProducts;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final shop = context.watch<ShopCubit>().state;
    final name = context.select<AppCubit, String>((c) => c.state.name);
    final now = DateTime.now();
    final flaggedToday = shop.incidents
        .where((i) => i.time.year == now.year && i.time.month == now.month && i.time.day == now.day)
        .length;

    final vendorChanges = shop.vendorAccounts.where((a) => a.detailsPending).toList();
    final orderSteps = [
      for (final o in shop.orders)
        if (ownerNextStep(o, incidents: shop.incidents) case final step?) (order: o, step: step),
    ];
    // Money first: flagged and unpaid-ready orders before production steps.
    int rank(NextStep s) => switch (s.label) {
      'Payment flagged' => 0,
      'Check payment' || 'Confirm online payment' => 1,
      'Scan pickup QR' => 2,
      _ => 3,
    };
    orderSteps.sort((a, b) => rank(a.step).compareTo(rank(b.step)));
    final lowStock = shop.products.where((p) => p.isLow).toList();
    final waitingOnCustomer = shop.orders.where((o) => o.needsApproval).length;
    final total = vendorChanges.length + orderSteps.length + lowStock.length;

    void push(Widget page) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

    return _HomeFrame(
      title: _greeting(context),
      subtitle:
          '$name · ${total == 0 ? context.tr('Everything is up to date.', 'Semua sudah dikemas kini.') : '$total ${context.tr('things need you today.', 'perkara perlu tindakan anda hari ini.')}'}',
      children: [
        // Counter tools: the two checks staff run with a customer in front of them.
        Row(
          children: [
            Expanded(
              child: _CounterButton(
                icon: Icons.receipt_long,
                title: context.tr('Check a payment', 'Semak bayaran'),
                subtitle: context.tr('AI reads the receipt', 'AI baca resit'),
                onTap: () => push(const AiCheckScreen()),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CounterButton(
                icon: Icons.qr_code_2,
                title: context.tr('Check counter QR', 'Semak QR kaunter'),
                subtitle: context.tr('Catch swapped stickers', 'Kesan pelekat ditukar'),
                primary: false,
                onTap: () => push(const AiCheckScreen(qrMode: true)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _SectionTitle(context.tr('Needs you', 'Perlu tindakan anda'), count: total),
        if (total == 0) _AllClear(context.tr('Nothing is waiting for you.', 'Tiada apa yang menunggu.')),
        if (total > 0)
          _Group(
            children: [
              for (final v in vendorChanges)
                _ActionCard(
                  icon: Icons.account_balance_outlined,
                  tone: Tone.danger,
                  title: '${v.companyName} changed bank details',
                  subtitle: 'Call them on a number you already know before you pay them again.',
                  action: 'Review the change',
                  onTap: () => push(const DashboardScreen()),
                ),
              for (final (:order, :step) in orderSteps)
                _ActionCard(
                  icon: switch (step.label) {
                    'Payment flagged' => Icons.gpp_bad_outlined,
                    'Check payment' || 'Confirm online payment' => Icons.payments_outlined,
                    'Scan pickup QR' => Icons.qr_code_scanner,
                    'Mark as ready' => Icons.inventory_2_outlined,
                    _ => Icons.brush_outlined,
                  },
                  tone: switch (step.label) {
                    'Payment flagged' => Tone.danger,
                    'Check payment' || 'Confirm online payment' => Tone.warning,
                    'Scan pickup QR' => Tone.success,
                    _ => Tone.info,
                  },
                  title: '${order.title} · #${order.id}',
                  subtitle: '${order.customer} · ${step.explanation}',
                  action: step.label,
                  onTap: () => openOrder(context, order.id),
                ),
              for (final p in lowStock)
                _ActionCard(
                  icon: Icons.inventory_outlined,
                  tone: Tone.warning,
                  title: '${p.name} is running low',
                  subtitle: '${count(p.stock)} ${p.stockUnit} left, reorder at ${count(p.reorderAt)}.',
                  action: 'Restock',
                  onTap: onSeeProducts,
                ),
            ],
          ),
        if (waitingOnCustomer > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              '$waitingOnCustomer ${waitingOnCustomer == 1 ? 'order is' : 'orders are'} waiting for the customer to approve the artwork.',
              style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _SectionTitle(context.tr('Today', 'Hari ini'))),
            TextButton(
              onPressed: () => push(const DashboardScreen()),
              child: Text(context.tr('Sales and incidents', 'Jualan dan insiden')),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _MiniStat(
                label: context.tr('Received', 'Diterima'),
                value: rm(shop.weekSales.last, decimals: false),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MiniStat(label: context.tr('New orders', 'Pesanan baru'), value: '${shop.ordersToday}'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _MiniStat(
                label: context.tr('Flagged', 'Ditanda'),
                value: '$flaggedToday',
                danger: flaggedToday > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: onSeeOrders,
            icon: const Icon(Icons.receipt_long),
            label: Text(context.tr('Open the order queue', 'Buka barisan pesanan')),
          ),
        ),
      ],
    );
  }
}

class _CounterButton extends StatelessWidget {
  const _CounterButton({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = true,
  });

  final bool primary;
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    final fg = primary ? s.onPrimary : s.onSurface;
    return Material(
      color: primary ? s.primary : s.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: primary ? BorderSide.none : BorderSide(color: s.onSurface, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: fg, size: 28),
              const SizedBox(height: 18),
              Text(
                title,
                style: t.textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(subtitle, style: t.textTheme.bodySmall?.copyWith(color: fg.withValues(alpha: 0.8))),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value, this.danger = false});

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, danger ? Tone.danger : Tone.neutral);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.fg)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(color: c.fg, fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
