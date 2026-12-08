import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/local_store.dart';
import 'data/repository.dart';
import 'data/secure_session_storage.dart';
import 'data/supabase_repository.dart';
import 'screens/lock.dart';
import 'screens/login.dart';
import 'screens/shell.dart';
import 'services.dart';
import 'state/app_cubit.dart';
import 'state/shop_cubit.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    authOptions: const FlutterAuthClientOptions(localStorage: SecureSessionStorage()),
  );
  final client = Supabase.instance.client;
  const useMockPaypal = bool.fromEnvironment('USE_MOCK_PAYPAL', defaultValue: false);
  paymentService = useMockPaypal ? LocalPaymentService() : SupabasePaymentService(client);
  final store = await PrefsLocalStore.open();
  runApp(TrustFlowApp(auth: SupabaseAuthRepository(client), shop: SupabaseShopRepository(client), store: store));
}

class TrustFlowApp extends StatelessWidget {
  const TrustFlowApp({super.key, required this.auth, required this.shop, this.store});

  final AuthRepository auth;
  final ShopRepository shop;

  /// Settings and cart kept on the phone; tests leave it out.
  final LocalStore? store;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => AppCubit(auth, store: store)..restoreSession()),
        BlocProvider(create: (_) => ShopCubit(shop, store: store)),
      ],
      // Live data follows the signed-in user: start it at sign-in, drop it
      // (and the cart) at sign-out.
      child: BlocListener<AppCubit, AppState>(
        listenWhen: (a, b) => a.profile?.id != b.profile?.id,
        listener: (context, app) {
          final shopCubit = context.read<ShopCubit>();
          app.loggedIn ? shopCubit.connect() : shopCubit.disconnect();
        },
        child: BlocBuilder<AppCubit, AppState>(
          buildWhen: (a, b) =>
              a.darkMode != b.darkMode || a.largeText != b.largeText || a.highContrast != b.highContrast,
          builder: (context, app) => MaterialApp(
            title: 'TrustFlow',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light, highContrast: app.highContrast),
            darkTheme: buildTheme(Brightness.dark, highContrast: app.highContrast),
            // Used when the phone itself asks for high contrast.
            highContrastTheme: buildTheme(Brightness.light, highContrast: true),
            highContrastDarkTheme: buildTheme(Brightness.dark, highContrast: true),
            themeMode: app.darkMode ? ThemeMode.dark : ThemeMode.light,
            // "Large" text setting scales on top of the phone's own text size.
            builder: (context, child) {
              final mq = MediaQuery.of(context);
              final scale = mq.textScaler.scale(1) * (app.largeText ? 1.2 : 1.0);
              return MediaQuery(
                data: mq.copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              );
            },
            home: const RootGate(),
          ),
        ),
      ),
    );
  }
}

/// Splash while the saved session loads, then login or the role's home screen.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _minimumSplashDone = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _minimumSplashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AppCubit, AppState>(
      buildWhen: (a, b) => a.status != b.status || a.profile?.id != b.profile?.id,
      builder: (context, app) {
        if (!_minimumSplashDone || app.status == AuthStatus.unknown) return const SplashScreen();
        return AnimatedSwitcher(
          duration: motionDuration(context, 300),
          child: app.loggedIn
              ? AppLockGate(
                  key: ValueKey(app.profile!.id),
                  child: RoleShell(role: app.role),
                )
              : const LoginScreen(),
        );
      },
    );
  }
}
