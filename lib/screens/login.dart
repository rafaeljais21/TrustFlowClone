import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/repository.dart';
import '../l10n.dart';
import '../models.dart';
import '../state/app_cubit.dart';
import '../theme.dart';
import '../widgets.dart';

class _Logo extends StatelessWidget {
  const _Logo({this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(size * 0.25)),
    child: Icon(Icons.verified_user, color: kBrandBlue, size: size * 0.6, semanticLabel: 'TrustFlow logo'),
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(
    backgroundColor: kBrandBlue,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Logo(size: 88),
          SizedBox(height: 16),
          Text(
            'TrustFlow',
            style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 24),
          SizedBox(width: 28, height: 28, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3)),
        ],
      ),
    ),
  );
}

/// Screen 1: Splash and login (all roles).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// Pilot accounts, filled in when a role is picked on the sign-in form.
  static const _pilotEmails = {
    Role.customer: 'harrish@example.com',
    Role.owner: 'owner@trustflow.test',
    Role.vendor: 'vendor@papersupplies.test',
  };

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController(text: _pilotEmails[Role.customer]);
  final _password = TextEditingController();
  Role _role = Role.customer;
  bool _creating = false;
  bool _obscure = true;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _pickRole(Role role) {
    setState(() {
      _role = role;
      final current = _email.text.trim();
      if (!_creating && (current.isEmpty || _pilotEmails.containsValue(current))) {
        _email.text = _pilotEmails[role]!;
      }
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final app = context.read<AppCubit>();
    try {
      if (_creating) {
        final result = await app.signUp(name: _name.text, email: _email.text, password: _password.text, role: _role);
        if (!mounted) return;
        if (result.needsEmailConfirmation) {
          setState(() => _creating = false);
          showSnack(context, 'Account created. Open the link in your email, then sign in.');
        } else if (result.profile!.role != _role) {
          showSnack(
            context,
            'Only the registered shop can be an owner. Your account is a ${result.profile!.role.label} account.',
          );
        }
      } else {
        final profile = await app.signIn(_email.text, _password.text);
        if (mounted && profile.role != _role) {
          showSnack(context, 'Signed in as ${profile.role.label}.');
        }
      }
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message);
    } catch (_) {
      if (mounted) showSnack(context, 'Could not reach the server. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final malay = context.select<AppCubit, bool>((c) => c.state.malay);
    final emailError = context.tr('Enter a valid email', 'Masukkan e-mel yang sah');
    final passwordError = context.tr('At least 8 characters', 'Sekurang-kurangnya 8 aksara');
    final nameError = context.tr('Enter your name', 'Masukkan nama anda');
    return Scaffold(
      backgroundColor: t.colorScheme.surface,
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Blue header
            Container(
              width: double.infinity,
              padding: EdgeInsets.fromLTRB(24, MediaQuery.paddingOf(context).top + 12, 16, 64),
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1F5AA6), Color(0xFF2F74C8)])),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: SegmentedButton<bool>(
                      style: SegmentedButton.styleFrom(
                        backgroundColor: Colors.white24,
                        foregroundColor: Colors.white,
                        selectedBackgroundColor: Colors.white,
                        selectedForegroundColor: kBrandBlue,
                        visualDensity: VisualDensity.compact,
                      ),
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: false, label: Text('EN'), tooltip: 'English'),
                        ButtonSegment(value: true, label: Text('BM'), tooltip: 'Bahasa Melayu'),
                      ],
                      selected: {malay},
                      onSelectionChanged: (s) => context.read<AppCubit>().setMalay(s.first),
                    ),
                  ),
                  const _Logo(),
                  const SizedBox(height: 12),
                  const Text(
                    'TrustFlow',
                    style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    context.tr(
                      'Verify every payment. Order, pay and invoice with confidence.',
                      'Sahkan setiap bayaran. Pesan, bayar dan invois dengan yakin.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ],
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -40),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      elevation: 3,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Form(
                          key: _form,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                _creating
                                    ? context.tr('Create account', 'Daftar akaun')
                                    : context.tr('Welcome back', 'Selamat kembali'),
                                style: t.textTheme.headlineSmall,
                              ),
                              Text(
                                _creating
                                    ? context.tr('Choose your role, then sign up', 'Pilih peranan, kemudian daftar')
                                    : context.tr(
                                        'Choose your mode, then sign in',
                                        'Pilih mod anda, kemudian log masuk',
                                      ),
                                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  for (final (role, icon, label) in [
                                    (Role.customer, Icons.person, context.tr('Customer', 'Pelanggan')),
                                    (Role.owner, Icons.storefront, context.tr('Shop owner', 'Pemilik kedai')),
                                    (Role.vendor, Icons.description, context.tr('Vendor', 'Pembekal')),
                                  ])
                                    Expanded(
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        child: _RoleTile(
                                          icon: icon,
                                          label: label,
                                          selected: _role == role,
                                          onTap: () => _pickRole(role),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              if (_creating) ...[
                                TextFormField(
                                  controller: _name,
                                  textCapitalization: TextCapitalization.words,
                                  autofillHints: const [AutofillHints.name],
                                  decoration: InputDecoration(
                                    labelText: _role == Role.vendor
                                        ? context.tr('Company name', 'Nama syarikat')
                                        : context.tr('Full name', 'Nama penuh'),
                                    prefixIcon: const Icon(Icons.badge),
                                  ),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? nameError : null,
                                ),
                                const SizedBox(height: 12),
                              ],
                              TextFormField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.email)),
                                validator: (v) =>
                                    (v == null || !RegExp(r'^\S+@\S+\.\S+$').hasMatch(v.trim())) ? emailError : null,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _password,
                                obscureText: _obscure,
                                autofillHints: const [AutofillHints.password],
                                decoration: InputDecoration(
                                  labelText: context.tr('Password', 'Kata laluan'),
                                  prefixIcon: const Icon(Icons.lock),
                                  suffixIcon: IconButton(
                                    tooltip: _obscure ? 'Show password' : 'Hide password',
                                    icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                                    onPressed: () => setState(() => _obscure = !_obscure),
                                  ),
                                ),
                                validator: (v) => (v == null || v.length < 8) ? passwordError : null,
                                onFieldSubmitted: (_) => _submit(),
                              ),
                              if (_creating)
                                const SizedBox(height: 16)
                              else
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: () => showSnack(
                                      context,
                                      'Ask the shop to reset your password. Self-service reset is coming soon.',
                                    ),
                                    child: Text(context.tr('Forgot password?', 'Lupa kata laluan?')),
                                  ),
                                ),
                              FilledButton.icon(
                                onPressed: _busy ? null : _submit,
                                icon: _busy
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : const Icon(Icons.arrow_forward),
                                label: Text(
                                  _creating
                                      ? context.tr('Create account', 'Daftar akaun')
                                      : context.tr('Sign in', 'Log masuk'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -24),
              child: Column(
                children: [
                  const Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      StatusChip(label: 'AI payment check', tone: Tone.info, icon: Icons.auto_awesome),
                      StatusChip(label: 'e-Invoice', tone: Tone.info, icon: Icons.description),
                      StatusChip(label: 'PayPal', tone: Tone.info, icon: Icons.credit_card),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _creating
                            ? context.tr('Already have an account?', 'Sudah ada akaun?')
                            : context.tr('New to TrustFlow?', 'Baru di TrustFlow?'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _creating = !_creating;
                                if (_creating && _pilotEmails.containsValue(_email.text.trim())) _email.clear();
                              }),
                        child: Text(
                          _creating ? context.tr('Sign in', 'Log masuk') : context.tr('Create account', 'Daftar akaun'),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock, size: 14, color: t.colorScheme.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Flexible(child: Text('Secured with Supabase Auth', style: t.textTheme.bodySmall)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? s.primaryContainer : s.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? s.primary : s.outlineVariant, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Column(
              children: [
                Icon(icon, color: selected ? s.onPrimaryContainer : s.onSurfaceVariant),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
