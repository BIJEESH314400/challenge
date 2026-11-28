import 'package:flutter_bloc/flutter_bloc.dart';

/// The four bottom-navigation tabs.
enum MainTab { home, inspector, history, review, profile }

/// Holds which tab is selected. Any screen inside the shell can switch tabs
/// (e.g. Home's "Open 3D Inspector" button) with
/// `context.read<MainShellCubit>().select(MainTab.inspector)`.
class MainShellCubit extends Cubit<MainTab> {
  MainShellCubit() : super(MainTab.home);

  void select(MainTab tab) => emit(tab);
}
