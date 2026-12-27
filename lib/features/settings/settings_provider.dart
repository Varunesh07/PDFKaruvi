import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/pdf_models.dart';

/// Minimal local-only user preferences (no accounts, sync, or telemetry).
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.defaultOutputDir,
    this.defaultImageFormat = ImageExportFormat.png,
    this.defaultImageDpi = 150,
    this.defaultPageSize = TargetPageSize.a4,
  });

  final ThemeMode themeMode;
  final String? defaultOutputDir;
  final ImageExportFormat defaultImageFormat;
  final int defaultImageDpi;
  final TargetPageSize defaultPageSize;

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? defaultOutputDir,
    bool clearOutputDir = false,
    ImageExportFormat? defaultImageFormat,
    int? defaultImageDpi,
    TargetPageSize? defaultPageSize,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    defaultOutputDir: clearOutputDir
        ? null
        : (defaultOutputDir ?? this.defaultOutputDir),
    defaultImageFormat: defaultImageFormat ?? this.defaultImageFormat,
    defaultImageDpi: defaultImageDpi ?? this.defaultImageDpi,
    defaultPageSize: defaultPageSize ?? this.defaultPageSize,
  );
}

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

class SettingsNotifier extends Notifier<AppSettings> {
  static const _kThemeMode = 'theme_mode';
  static const _kOutputDir = 'default_output_dir';
  static const _kImageFormat = 'default_image_format';
  static const _kImageDpi = 'default_image_dpi';
  static const _kPageSize = 'default_page_size';

  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    if (prefs == null) return const AppSettings();

    final themeName = prefs.getString(_kThemeMode);
    final theme = ThemeMode.values.firstWhere(
      (m) => m.name == themeName,
      orElse: () => ThemeMode.system,
    );

    final fmtName = prefs.getString(_kImageFormat);
    final fmt = ImageExportFormat.values.firstWhere(
      (f) => f.name == fmtName,
      orElse: () => ImageExportFormat.png,
    );

    final dpi = prefs.getInt(_kImageDpi) ?? 150;
    final safeDpi = const [72, 150, 300].contains(dpi) ? dpi : 150;

    final sizeName = prefs.getString(_kPageSize);
    final size = TargetPageSize.values.firstWhere(
      (s) => s.name == sizeName,
      orElse: () => TargetPageSize.a4,
    );

    return AppSettings(
      themeMode: theme,
      defaultOutputDir: prefs.getString(_kOutputDir),
      defaultImageFormat: fmt,
      defaultImageDpi: safeDpi,
      defaultPageSize: size,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await ref.read(sharedPreferencesProvider)?.setString(_kThemeMode, mode.name);
  }

  Future<void> setDefaultOutputDir(String? dir) async {
    state = dir == null || dir.isEmpty
        ? state.copyWith(clearOutputDir: true)
        : state.copyWith(defaultOutputDir: dir);
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) return;
    if (dir == null || dir.isEmpty) {
      await prefs.remove(_kOutputDir);
    } else {
      await prefs.setString(_kOutputDir, dir);
    }
  }

  Future<void> setDefaultImageFormat(ImageExportFormat format) async {
    state = state.copyWith(defaultImageFormat: format);
    await ref
        .read(sharedPreferencesProvider)
        ?.setString(_kImageFormat, format.name);
  }

  Future<void> setDefaultImageDpi(int dpi) async {
    state = state.copyWith(defaultImageDpi: dpi);
    await ref.read(sharedPreferencesProvider)?.setInt(_kImageDpi, dpi);
  }

  Future<void> setDefaultPageSize(TargetPageSize size) async {
    state = state.copyWith(defaultPageSize: size);
    await ref.read(sharedPreferencesProvider)?.setString(_kPageSize, size.name);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
