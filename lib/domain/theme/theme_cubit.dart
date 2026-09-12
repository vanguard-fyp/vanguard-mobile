import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit(this._preferences)
      : super(
          ThemeMode.values.firstWhere(
            (mode) => mode.name == _preferences.getString(_key),
            orElse: () => ThemeMode.system,
          ),
        );

  static const _key = 'theme_mode';
  final SharedPreferences _preferences;

  Future<void> toggle() async {
    final next = switch (state) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.light,
      _ => ThemeMode.light,
    };
    emit(next);
    await _preferences.setString(_key, next.name);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    emit(mode);
    await _preferences.setString(_key, mode.name);
  }
}
