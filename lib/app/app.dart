import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/extract_pages/extract_pages_screen.dart';
import '../features/home/home_screen.dart';
import '../features/home/tool_definitions.dart';
import '../features/image_to_pdf/image_to_pdf_screen.dart';
import '../features/merge_pdf/merge_pdf_screen.dart';
import '../features/pdf_to_image/pdf_to_image_screen.dart';
import '../features/remove_pages/remove_pages_screen.dart';
import '../features/reorder_pages/reorder_pages_screen.dart';
import '../features/rotate_pages/rotate_pages_screen.dart';
import '../features/settings/settings_provider.dart';
import '../features/settings/settings_screen.dart';
import '../features/split_pdf/split_pdf_screen.dart';
import 'theme/app_theme.dart';

class PdfKaruviApp extends ConsumerWidget {
  const PdfKaruviApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: 'PDF Karuvi',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('en')],
      home: Builder(
        builder: (context) => HomeScreen(
          onOpenTool: (toolId) {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _buildToolScreen(toolId),
              ),
            );
          },
          onOpenSettings: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const SettingsScreen(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildToolScreen(PdfToolId id) {
    return switch (id) {
      PdfToolId.mergePdf => const MergePdfScreen(),
      PdfToolId.splitPdf => const SplitPdfScreen(),
      PdfToolId.extractPages => const ExtractPagesScreen(),
      PdfToolId.removePages => const RemovePagesScreen(),
      PdfToolId.reorderPages => const ReorderPagesScreen(),
      PdfToolId.rotatePages => const RotatePagesScreen(),
      PdfToolId.imageToPdf => const ImageToPdfScreen(),
      PdfToolId.pdfToImage => const PdfToImageScreen(),
    };
  }
}
