import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../l10n.dart';
import '../models.dart';
import '../state/shop_cubit.dart';
import '../widgets.dart';

/// Screen 8: owner dashboard with an incidents tab.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final shop = context.watch<ShopCubit>().state;
    final pending = shop.vendorAccounts.where((a) => a.detailsPending).isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Dashboard', 'Papan pemuka')),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            icon: Badge(isLabelVisible: pending, child: const Icon(Icons.notifications)),
            onPressed: () => showSnack(
              context,
              pending ? 'A vendor changed their bank details. Review it on the Overview tab.' : 'No new notifications.',
            ),
          ),
        ],
      ),
      body: !shop.loaded
          ? const LoadingView()
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    PillTabs<int>(
                      tabs: [
                        PillTab(0, context.tr('Overview', 'Ringkasan')),
                        PillTab(1, '${context.tr('Incidents', 'Insiden')} · ${shop.incidents.length}'),
                      ],
                      selected: _tab,
                      onChanged: (v) => setState(() => _tab = v),
                    ),
                    const SizedBox(height: 16),
                    if (_tab == 0) ..._overview(context, shop) else ..._incidents(context, shop.incidents),
                  ],
                ),
              ),
            ),
    );
  }

  List<Widget> _overview(BuildContext context, ShopState shop) {
    final t = Theme.of(context);
    final warning = toneColors(context, Tone.warning);
    final now = DateTime.now();
    final flaggedToday = shop.incidents
        .where((i) => i.time.year == now.year && i.time.month == now.month && i.time.day == now.day)
        .length;
    return [
      for (final vendor in shop.vendorAccounts.where((a) => a.detailsPending)) ...[
        Card(
          color: warning.bg,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Vendor changed bank details', style: t.textTheme.titleMedium?.copyWith(color: warning.fg)),
                const SizedBox(height: 4),
                Text(
                  '${vendor.companyName} asked to change their payment account. '
                  'Call the vendor on a number you already know before you confirm.',
                  style: TextStyle(color: warning.fg),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: () => runAction(
                    context,
                    () => context.read<ShopCubit>().confirmVendorDetails(vendor.vendorId),
                    done: 'New vendor details confirmed.',
                  ),
                  child: const Text('I called the vendor, confirm'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
      ],
      Row(
        children: [
          Expanded(
            child: _Stat(label: 'Today', value: rm(shop.weekSales.last, decimals: false), tone: Tone.info),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(label: 'Orders', value: '${shop.ordersToday}', tone: Tone.success),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Stat(label: 'Flagged', value: '$flaggedToday', tone: Tone.danger),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Sales, last 7 days', style: t.textTheme.titleMedium)),
                  Text('RM', style: t.textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 12),
              _SalesChart(days: shop.last7Days, values: shop.weekSales),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(child: Text('Latest incidents', style: t.textTheme.titleMedium)),
                  TextButton(onPressed: () => setState(() => _tab = 1), child: const Text('See all')),
                ],
              ),
              if (shop.incidents.isEmpty)
                const Padding(padding: EdgeInsets.all(12), child: Text('No incidents so far.'))
              else
                for (final i in shop.incidents.take(3)) _IncidentTile(incident: i),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _incidents(BuildContext context, List<Incident> incidents) {
    if (incidents.isEmpty) {
      return const [
        EmptyState(icon: Icons.verified_user, title: 'No incidents', message: 'High-risk checks are saved here.'),
      ];
    }
    return [
      Card(
        child: Column(children: [for (final i in incidents) _IncidentTile(incident: i, showDetail: true)]),
      ),
    ];
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.tone});

  final String label;
  final String value;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final c = toneColors(context, tone);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.fg)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(color: c.fg, fontSize: 24, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalesChart extends StatelessWidget {
  const _SalesChart({required this.days, required this.values});

  final List<DateTime> days;
  final List<double> values;
  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final labels = [for (final d in days) _names[d.weekday - 1]];
    final top = values.reduce(math.max);
    final summary = [for (var i = 0; i < values.length; i++) '${labels[i]} ${rm(values[i], decimals: false)}']
        .join(', ');
    return Semantics(
      label: 'Sales chart, last 7 days: $summary',
      excludeSemantics: true,
      child: SizedBox(
        height: 160,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: FractionallySizedBox(
                            heightFactor: top == 0 ? 0 : values[i] / top,
                            widthFactor: 1,
                            child: Container(
                              decoration: BoxDecoration(
                                color: i == values.length - 1 ? s.primary : s.primaryContainer,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(labels[i], style: Theme.of(context).textTheme.labelSmall),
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

class _IncidentTile extends StatelessWidget {
  const _IncidentTile({required this.incident, this.showDetail = false});

  final Incident incident;
  final bool showDetail;

  @override
  Widget build(BuildContext context) {
    final i = incident;
    final tone = i.kind == IncidentKind.receipt ? Tone.warning : Tone.danger;
    final c = toneColors(context, tone);
    final where = i.orderId.isEmpty ? 'At the counter' : '#${i.orderId}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: CircleAvatar(
        backgroundColor: c.bg,
        child: Icon(i.kind == IncidentKind.receipt ? Icons.warning_amber : Icons.flag, color: c.fg),
      ),
      title: Text(i.title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(showDetail ? '$where · ${hhmm(i.time)}\n${i.detail}' : '$where · ${hhmm(i.time)}'),
      isThreeLine: showDetail,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(i.title),
          content: Text('$where at ${hhmm(i.time)}\n\n${i.detail}'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
        ),
      ),
    );
  }
}
