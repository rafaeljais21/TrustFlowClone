import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'state/app_cubit.dart';

/// Minimal English / Bahasa Melayu switch for the main labels.
/// Call only from `build` methods, since it subscribes to language changes.
extension Tr on BuildContext {
  String tr(String en, String bm) => select<AppCubit, bool>((c) => c.state.malay) ? bm : en;
}
