import 'package:flutter_bloc/flutter_bloc.dart';

import '../models.dart';

/// Session and settings: who is signed in, which role, and display options.
class AppState {
  const AppState({
    this.loggedIn = false,
    this.role = Role.customer,
    this.name = '',
    this.email = '',
    this.darkMode = false,
    this.largeText = false,
    this.malay = false,
    this.proPlan = false,
  });

  final bool loggedIn;
  final Role role;
  final String name;
  final String email;
  final bool darkMode;
  final bool largeText;
  final bool malay;
  final bool proPlan;

  String get initials {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  AppState copyWith({
    bool? loggedIn,
    Role? role,
    String? name,
    String? email,
    bool? darkMode,
    bool? largeText,
    bool? malay,
    bool? proPlan,
  }) => AppState(
    loggedIn: loggedIn ?? this.loggedIn,
    role: role ?? this.role,
    name: name ?? this.name,
    email: email ?? this.email,
    darkMode: darkMode ?? this.darkMode,
    largeText: largeText ?? this.largeText,
    malay: malay ?? this.malay,
    proPlan: proPlan ?? this.proPlan,
  );
}

class AppCubit extends Cubit<AppState> {
  AppCubit() : super(const AppState());

  /// Local sign-in for the prototype. With Firebase Auth the role will come
  /// from the user's Firestore profile instead of the picker.
  void login(Role role, String email) =>
      emit(state.copyWith(loggedIn: true, role: role, email: email.trim(), name: _nameFrom(email)));

  void logout() => emit(state.copyWith(loggedIn: false));
  void setRole(Role role) => emit(state.copyWith(role: role));
  void setDarkMode(bool value) => emit(state.copyWith(darkMode: value));
  void setLargeText(bool value) => emit(state.copyWith(largeText: value));
  void setMalay(bool value) => emit(state.copyWith(malay: value));
  void setProPlan(bool value) => emit(state.copyWith(proPlan: value));

  static const _knownUsers = {'harrish@example.com': 'Harrish Govind'};

  /// Display name for the profile screen, e.g. "siti.aminah@x.com" -> "Siti Aminah".
  static String _nameFrom(String email) {
    final known = _knownUsers[email.trim().toLowerCase()];
    if (known != null) return known;
    final local = email.trim().split('@').first;
    final parts = local.split(RegExp(r'[._\-\d]+')).where((p) => p.isNotEmpty);
    if (parts.isEmpty) return 'TrustFlow user';
    return parts.map((p) => p[0].toUpperCase() + p.substring(1)).join(' ');
  }
}
