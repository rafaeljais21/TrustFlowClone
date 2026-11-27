import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'screens/login.dart';
import 'screens/shell.dart';
import 'state/app_cubit.dart';
import 'state/shop_cubit.dart';
import 'theme.dart';

void main() => runApp(const TrustFlowApp());

class TrustFlowApp extends StatelessWidget {
  const TrustFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => AppCubit()),
        BlocProvider(create: (_) => ShopCubit()),
      ],
      child: BlocBuilder<AppCubit, AppState>(
        buildWhen: (a, b) => a.darkMode != b.darkMode || a.largeText != b.largeText,
        builder: (context, app) => MaterialApp(
          title: 'TrustFlow',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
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
    );
  }
}

/// Splash first, then login or the home screen for the signed-in role.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splash = true;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 1200), () {
      if (mounted) setState(() => _splash = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_splash) return const SplashScreen();
    return BlocBuilder<AppCubit, AppState>(
      buildWhen: (a, b) => a.loggedIn != b.loggedIn || a.role != b.role,
      builder: (context, app) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: app.loggedIn ? RoleShell(key: ValueKey(app.role), role: app.role) : const LoginScreen(),
      ),
    );
  }
}
