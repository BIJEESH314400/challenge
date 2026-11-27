import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/config/config.dart';
import '../core/services/secure_storage_service.dart';
import '../core/utils/dependencyInjection/api_service_launcher.dart';
import 'theme_state.dart';

/// Light / dark mode, persisted in secure storage.
class ThemeCubit extends Cubit<ThemeState> {
  ThemeCubit({SecureStorageService? storage})
      : _storage = storage ?? getIt<SecureStorageService>(),
        super(ThemeState.initial()) {
    _loadTheme();
  }

  final SecureStorageService _storage;

  Future<void> toggleTheme() async {
    final bool newIsDark = !state.isDark;
    emit(state.copyWith(
      themeMode: newIsDark ? ThemeMode.dark : ThemeMode.light,
    ));
    try {
      await _storage.write(Config.keyThemeIsDark, newIsDark.toString());
    } catch (e) {
      debugPrint('ThemeCubit: failed to save theme: $e');
    }
  }

  Future<void> _loadTheme() async {
    try {
      final String? stored = await _storage.read(Config.keyThemeIsDark);
      if (isClosed) return;
      emit(state.copyWith(
        themeMode: stored == 'true' ? ThemeMode.dark : ThemeMode.light,
      ));
    } catch (e) {
      debugPrint('ThemeCubit: failed to load theme: $e');
    }
  }
}
