import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:local_auth/local_auth.dart';

import '../l10n.dart';
import '../state/app_cubit.dart';

final _auth = LocalAuthentication();

/// Asks for the fingerprint, face or phone PIN. False if cancelled or the
/// phone has no lock set up.
Future<bool> confirmItsYou(String reason) async {
  try {
    if (!await _auth.isDeviceSupported()) return false;
    return await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
  } catch (_) {
    return false;
  }
}

/// Covers [child] with a lock screen when fingerprint lock is on: at launch,
/// and when the app comes back after more than [relockAfter] in the
/// background. Short trips (camera, gallery, PayPal) do not lock it.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.child, this.relockAfter = const Duration(seconds: 30)});

  final Widget child;
  final Duration relockAfter;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> with WidgetsBindingObserver {
  late bool _locked = context.read<AppCubit>().state.biometricLock;
  DateTime? _leftAt;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_locked) WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) {
      _leftAt ??= DateTime.now();
    } else if (s == AppLifecycleState.resumed) {
      final away = _leftAt == null ? Duration.zero : DateTime.now().difference(_leftAt!);
      _leftAt = null;
      if (context.read<AppCubit>().state.biometricLock && away > widget.relockAfter && !_locked) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    final ok = await confirmItsYou('Unlock TrustFlow');
    _asking = false;
    if (ok && mounted) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) {
    // Turning the lock off in Profile unlocks straight away.
    final enabled = context.select<AppCubit, bool>((c) => c.state.biometricLock);
    if (!_locked || !enabled) return widget.child;
    final t = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock, size: 64, color: t.colorScheme.primary),
                const SizedBox(height: 16),
                Text(context.tr('TrustFlow is locked', 'TrustFlow dikunci'), style: t.textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Your orders and payment checks are protected. Use your fingerprint or phone PIN to open.',
                    'Pesanan dan semakan bayaran anda dilindungi. Guna cap jari atau PIN telefon untuk buka.',
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(context.tr('Unlock', 'Buka')),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => context.read<AppCubit>().signOut(),
                  child: Text(context.tr('Sign out instead', 'Log keluar')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
