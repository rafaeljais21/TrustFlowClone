import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/repository.dart';
import '../l10n.dart';
import '../models.dart';
import '../paypal_flow.dart';
import '../services.dart';
import '../state/app_cubit.dart';
import '../widgets.dart';
import 'lock.dart';

/// Screen 12: profile, settings and plans.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  static String _roleLabel(BuildContext context, Role role) => switch (role) {
    Role.customer => context.tr('Customer', 'Pelanggan'),
    Role.owner => context.tr('Shop owner', 'Pemilik kedai'),
    Role.vendor => context.tr('Vendor', 'Pembekal'),
  };

  static IconData _roleIcon(Role role) => switch (role) {
    Role.customer => Icons.person,
    Role.owner => Icons.storefront,
    Role.vendor => Icons.local_shipping,
  };

  Future<void> _upgrade(BuildContext context) async {
    final app = context.read<AppCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Upgrade to Shop Pro'),
        content: const Text(
          'RM 19 / month recurring subscription through PayPal Sandbox. No real money is charged.\n\n'
          '• No ad banner\n• Unlimited AI receipt checks\n• Cancel any time from Profile',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Subscribe')),
        ],
      ),
    );
    if (!(ok ?? false) || !context.mounted) return;
    showSnack(context, 'Creating PayPal Sandbox subscription…');

    final SubscriptionSession session;
    try {
      session = await paymentService.startSubscription();
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message);
      return;
    } catch (_) {
      if (context.mounted) showSnack(context, 'Could not start PayPal subscription. Please try again.');
      return;
    }
    if (!context.mounted) return;

    // Record the pending subscription ID on the UI until PayPal confirms ACTIVE.
    app.applySubscription(proPlan: false, subscriptionId: session.subscriptionId, status: 'pending');

    SubscriptionResult? result;
    if (session.requiresApproval) {
      final malay = app.state.malay;
      result = await runPayPalApproval<SubscriptionResult>(
        context,
        approveUrl: session.approveUrl!,
        title: malay ? 'Langgan di PayPal Sandbox' : 'Subscribe in PayPal Sandbox',
        summary: 'Shop Pro · RM 19.00 / month',
        referenceLabel: 'Subscription ID',
        referenceId: session.subscriptionId,
        confirmLabel: malay ? 'Saya sudah langgan — Aktifkan Shop Pro' : "I've subscribed — Activate Shop Pro",
        onVerify: () async {
          final res = await paymentService.confirmSubscription(session.subscriptionId);
          if (res.pendingApproval) return PayPalVerifyOutcome.pending(res.message);
          if (!res.proPlan) {
            throw AppException(res.message ?? 'PayPal subscription is not active (status: ${res.status}).');
          }
          return PayPalVerifyOutcome.completed(res);
        },
      );
      if (!context.mounted) return;
      if (result == null) {
        showSnack(context, 'Subscription not completed yet. You can check its status below any time.');
        return;
      }
    } else {
      try {
        result = await paymentService.confirmSubscription(session.subscriptionId);
      } on AppException catch (e) {
        if (context.mounted) showSnack(context, e.message);
        return;
      }
      if (!context.mounted) return;
    }

    if (result.proPlan) {
      app.applySubscription(
        proPlan: true,
        subscriptionId: result.subscriptionId ?? session.subscriptionId,
        status: result.status,
      );
      showSnack(context, 'You are on Shop Pro (${result.subscriptionId ?? session.subscriptionId}).');
    } else {
      showSnack(context, result.message ?? 'Subscription did not go through. Nothing was charged.');
    }
  }

  Future<void> _syncSubscription(BuildContext context) async {
    final app = context.read<AppCubit>();
    await runAction(context, () async {
      final result = await paymentService.syncSubscription();
      app.applySubscription(
        proPlan: result.proPlan,
        subscriptionId: result.subscriptionId ?? app.state.paypalSubscriptionId,
        status: result.status,
      );
      if (context.mounted) {
        showSnack(
          context,
          result.proPlan
              ? 'Shop Pro is active on PayPal.'
              : result.pendingApproval
              ? 'Subscription is still waiting for PayPal approval.'
              : 'Subscription status: ${result.status}.',
        );
      }
    });
  }

  Future<void> _cancelSubscription(BuildContext context) async {
    final app = context.read<AppCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel Shop Pro?'),
        content: const Text(
          'This cancels your RM 19 / month recurring subscription in PayPal Sandbox and switches your account back to Free.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep Pro')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel subscription')),
        ],
      ),
    );
    if (!(ok ?? false) || !context.mounted) return;
    await runAction(context, () async {
      final result = await paymentService.cancelSubscription();
      app.applySubscription(
        proPlan: result.proPlan,
        subscriptionId: result.subscriptionId ?? app.state.paypalSubscriptionId,
        status: result.status,
      );
    }, done: 'Shop Pro subscription cancelled. You are back on the Free plan.');
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final app = context.watch<AppCubit>().state;
    final cubit = context.read<AppCubit>();
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Profile', 'Profil'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: t.colorScheme.primaryContainer,
                    child: Text(
                      app.initials,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: t.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(app.name, style: t.textTheme.titleLarge),
                        Text(app.email, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                        const SizedBox(height: 6),
                        StatusChip(label: _roleLabel(context, app.role), tone: Tone.info, icon: _roleIcon(app.role)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _PlanCard(
                      title: 'Free',
                      price: 'RM 0',
                      note: 'Ad banner shown',
                      selected: !app.proPlan,
                      onTap: app.proPlan ? () => _cancelSubscription(context) : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PlanCard(
                      title: 'Shop Pro',
                      price: 'RM 19 / mo',
                      note: 'No ads · AI checks',
                      selected: app.proPlan,
                      onTap: app.proPlan ? null : () => _upgrade(context),
                    ),
                  ),
                ],
              ),
              if (app.proPlan || app.paypalSubscriptionId != null) ...[
                const SizedBox(height: 12),
                _SubscriptionCard(
                  proPlan: app.proPlan,
                  subscriptionId: app.paypalSubscriptionId,
                  status: app.subscriptionStatus,
                  onSync: () => _syncSubscription(context),
                  onCancel: app.proPlan ? () => _cancelSubscription(context) : null,
                ),
              ],
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      title: Text(context.tr('Text size', 'Saiz teks')),
                      trailing: StatusChip(label: app.largeText ? 'Large' : 'Normal', tone: Tone.info),
                      onTap: () => cubit.setLargeText(!app.largeText),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: Text(context.tr('Language', 'Bahasa')),
                      trailing: StatusChip(label: app.malay ? 'Bahasa Melayu' : 'English', tone: Tone.info),
                      onTap: () => cubit.setMalay(!app.malay),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: Text(context.tr('High contrast', 'Kontras tinggi')),
                      subtitle: Text(
                        context.tr('Darker text and clearer borders', 'Teks lebih jelas dan sempadan tegas'),
                      ),
                      value: app.highContrast,
                      onChanged: cubit.setHighContrast,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      title: Text(context.tr('Dark mode', 'Mod gelap')),
                      value: app.darkMode,
                      onChanged: cubit.setDarkMode,
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.fingerprint),
                      title: Text(context.tr('Fingerprint lock', 'Kunci cap jari')),
                      subtitle: Text(
                        context.tr('Ask for it when TrustFlow opens', 'Diminta setiap kali TrustFlow dibuka'),
                      ),
                      value: app.biometricLock,
                      onChanged: (on) async {
                        if (!on) return cubit.setBiometricLock(false);
                        // Prove it works before relying on it, so nobody locks themselves out.
                        if (await confirmItsYou('Turn on fingerprint lock')) {
                          cubit.setBiometricLock(true);
                        } else if (context.mounted) {
                          showSnack(context, 'Set up a fingerprint or screen lock on your phone first.');
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      title: const Text('Privacy (PDPA)'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Your data'),
                          content: const SingleChildScrollView(
                            child: Text(
                              'TrustFlow keeps only what it needs to run your orders.\n\n'
                              '• Receipt images are deleted automatically after the check.\n'
                              '• Orders and documents are stored in Supabase (Singapore region).\n'
                              '• Each account can only see its own orders.\n'
                              '• API keys stay on the server, never in the app.\n'
                              '• Your location is used only when you ask. Addresses and positions you look up '
                              'are sent to OpenStreetMap.\n'
                              '• You can ask the shop to delete your data at any time.',
                            ),
                          ),
                          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Close'))],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(Icons.logout, color: t.colorScheme.error),
                      title: Text(context.tr('Sign out', 'Log keluar'), style: TextStyle(color: t.colorScheme.error)),
                      onTap: cubit.signOut,
                    ),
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

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.proPlan,
    required this.subscriptionId,
    required this.status,
    required this.onSync,
    this.onCancel,
  });

  final bool proPlan;
  final String? subscriptionId;
  final String status;
  final VoidCallback onSync;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final (String label, Tone tone, IconData icon) = switch (status) {
      'active' => ('Active', Tone.success, Icons.verified),
      'pending' => ('Pending approval', Tone.warning, Icons.hourglass_top),
      'suspended' => ('Suspended', Tone.danger, Icons.pause_circle),
      'expired' => ('Expired', Tone.neutral, Icons.history),
      'cancelled' => ('Cancelled', Tone.neutral, Icons.cancel_outlined),
      _ => proPlan ? ('Active', Tone.success, Icons.verified) : ('Inactive', Tone.neutral, Icons.info_outline),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('PayPal subscription', style: t.textTheme.titleSmall)),
                const SizedBox(width: 8),
                StatusChip(label: label, tone: tone, icon: icon),
              ],
            ),
            if (subscriptionId != null && subscriptionId!.isNotEmpty) ...[
              const SizedBox(height: 6),
              KeyValueRow('Subscription ID', subscriptionId!),
            ],
            const SizedBox(height: 4),
            Text('RM 19.00 / month · PayPal Sandbox', style: t.textTheme.bodySmall),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: onSync,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Check status'),
                ),
                if (onCancel != null)
                  TextButton(
                    onPressed: onCancel,
                    child: Text('Cancel subscription', style: TextStyle(color: t.colorScheme.error)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.title, required this.price, required this.note, required this.selected, this.onTap});

  final String title;
  final String price;
  final String note;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final s = t.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? s.primaryContainer : s.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? s.primary : s.outlineVariant, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  price,
                  style: t.textTheme.titleLarge?.copyWith(color: s.primary, fontWeight: FontWeight.w700),
                ),
                Text(note, style: t.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
