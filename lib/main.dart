import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'core/services/temp_file_manager.dart';
import 'features/settings/settings_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize PDFium bindings for native rendering and structural manipulation.
  pdfrxFlutterInitialize();

  // Sweep orphaned temporary job directories from prior interrupted sessions.
  final tempManager = TempFileManager();
  await tempManager.sweepOrphanedDirs();

  // Load local-only preferences (no network, no accounts, no telemetry).
  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: const PdfKaruviApp(),
    ),
  );
}
