import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_karuvi/app/app.dart';
import 'package:pdf_karuvi/features/home/tool_definitions.dart';

void main() {
  testWidgets('Home screen lists exactly 8 tools on desktop viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: PdfKaruviApp()));
    await tester.pumpAndSettle();

    expect(kAllTools.length, 8);
    expect(find.text('Organize PDF'), findsOneWidget);
    expect(find.text('Convert PDF'), findsOneWidget);
    for (final tool in kAllTools) {
      expect(find.text(tool.title), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home screen renders cleanly on mobile viewport without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: PdfKaruviApp()));
    await tester.pumpAndSettle();

    for (final tool in kAllTools) {
      expect(find.text(tool.title), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('Settings screen opens and switches theme mode', (tester) async {
    tester.view.physicalSize = const Size(1024, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: PdfKaruviApp()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('APPEARANCE'), findsOneWidget);
    expect(find.text('v1.0.0'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
