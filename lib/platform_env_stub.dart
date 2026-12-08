/// Web builds do not run under `dart:io` `flutter test`.
const bool isFlutterTest = false;

/// `SocketException` does not exist on web.
bool isSocketException(Object error) => false;
