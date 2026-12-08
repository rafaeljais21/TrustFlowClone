import 'package:flutter_bloc/flutter_bloc.dart';

import '../data/local_store.dart';
import '../data/repository.dart';
import '../models.dart';

enum AuthStatus { unknown, signedOut, signedIn }

/// Who is signed in, plus display settings kept on this phone.
class AppState {
  const AppState({
    this.status = AuthStatus.unknown,
    this.profile,
    this.darkMode = false,
    this.largeText = false,
    this.highContrast = false,
    this.malay = false,
    this.biometricLock = false,
  });

  final AuthStatus status;
  final UserProfile? profile;
  final bool darkMode;
  final bool largeText;

  /// Stronger text and border colours, for low vision or bright sunlight.
  final bool highContrast;
  final bool malay;

  /// Ask for a fingerprint (or the phone's PIN) when the app opens.
  final bool biometricLock;

  bool get loggedIn => status == AuthStatus.signedIn && profile != null;
  Role get role => profile?.role ?? Role.customer;
  String get name => profile?.name ?? '';
  String get email => profile?.email ?? '';
  bool get proPlan => profile?.proPlan ?? false;
  String? get paypalSubscriptionId => profile?.paypalSubscriptionId;
  String get subscriptionStatus => profile?.subscriptionStatus ?? 'none';
  String get initials => profile?.initials ?? '?';

  AppState withProfile(AuthStatus status, UserProfile? profile) => AppState(
    status: status,
    profile: profile,
    darkMode: darkMode,
    largeText: largeText,
    highContrast: highContrast,
    malay: malay,
    biometricLock: biometricLock,
  );

  AppState copyWith({bool? darkMode, bool? largeText, bool? highContrast, bool? malay, bool? biometricLock}) =>
      AppState(
        status: status,
        profile: profile,
        darkMode: darkMode ?? this.darkMode,
        largeText: largeText ?? this.largeText,
        highContrast: highContrast ?? this.highContrast,
        malay: malay ?? this.malay,
        biometricLock: biometricLock ?? this.biometricLock,
      );
}

class AppCubit extends Cubit<AppState> {
  /// Settings saved on this phone are restored straight away.
  AppCubit(this._auth, {LocalStore? store}) : _store = store ?? MemoryLocalStore(), super(const AppState()) {
    emit(
      state.copyWith(
        darkMode: _store.getBool(Prefs.darkMode),
        largeText: _store.getBool(Prefs.largeText),
        highContrast: _store.getBool(Prefs.highContrast),
        malay: _store.getBool(Prefs.malay),
        biometricLock: _store.getBool(Prefs.biometricLock),
      ),
    );
  }

  final AuthRepository _auth;
  final LocalStore _store;

  /// Picks up a saved session so users stay signed in between launches.
  Future<void> restoreSession() async {
    final profile = await _auth.restoreSession();
    emit(state.withProfile(profile == null ? AuthStatus.signedOut : AuthStatus.signedIn, profile));
  }

  /// Throws [AppException] with a message for the user when sign-in fails.
  Future<UserProfile> signIn(String email, String password) async {
    final profile = await _auth.signIn(email: email, password: password);
    emit(state.withProfile(AuthStatus.signedIn, profile));
    return profile;
  }

  Future<SignUpResult> signUp({
    required String name,
    required String email,
    required String password,
    required Role role,
  }) async {
    final result = await _auth.signUp(name: name, email: email, password: password, role: role);
    if (result.profile != null) emit(state.withProfile(AuthStatus.signedIn, result.profile));
    return result;
  }

  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } finally {
      emit(state.withProfile(AuthStatus.signedOut, null));
    }
  }

  Future<void> setProPlan(bool value) async {
    await _auth.setProPlan(value);
    final p = state.profile;
    if (p != null) {
      emit(
        state.withProfile(state.status, p.copyWith(proPlan: value, subscriptionStatus: value ? 'active' : 'cancelled')),
      );
    }
  }

  /// Applies a server-verified PayPal subscription update to the current session.
  void applySubscription({required bool proPlan, String? subscriptionId, required String status}) {
    final p = state.profile;
    if (p == null) return;
    emit(
      state.withProfile(
        state.status,
        p.copyWith(proPlan: proPlan, paypalSubscriptionId: subscriptionId, subscriptionStatus: status),
      ),
    );
  }

  /// Reloads the profile from the server so plan and subscription fields stay fresh.
  Future<void> refreshProfile() async {
    final profile = await _auth.refreshProfile();
    if (profile != null) emit(state.withProfile(AuthStatus.signedIn, profile));
  }

  void setDarkMode(bool value) {
    emit(state.copyWith(darkMode: value));
    _store.setBool(Prefs.darkMode, value);
  }

  void setLargeText(bool value) {
    emit(state.copyWith(largeText: value));
    _store.setBool(Prefs.largeText, value);
  }

  void setHighContrast(bool value) {
    emit(state.copyWith(highContrast: value));
    _store.setBool(Prefs.highContrast, value);
  }

  void setMalay(bool value) {
    emit(state.copyWith(malay: value));
    _store.setBool(Prefs.malay, value);
  }

  void setBiometricLock(bool value) {
    emit(state.copyWith(biometricLock: value));
    _store.setBool(Prefs.biometricLock, value);
  }
}
