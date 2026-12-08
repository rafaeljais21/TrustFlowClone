import 'dart:io';

/// True when running under `flutter test`.
final bool isFlutterTest = Platform.environment.containsKey('FLUTTER_TEST');

/// True when [error] is a low-level network socket failure.
bool isSocketException(Object error) => error is SocketException;
