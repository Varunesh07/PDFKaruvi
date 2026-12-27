import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/pdf_models.dart';
import '../../core/services/export_coordinator.dart';
import 'settings_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const String appVersion = '1.0.0';
  static const String repoUrl = 'https://github.com/Varunesh07/PDFKaruvi';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _SectionHeader('Appearance', theme),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme',
                        style: TextStyle(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<ThemeMode>(
                          segments: const [
                            ButtonSegment(
                              value: ThemeMode.system,
                              label: Text('System'),
                              icon: Icon(Icons.brightness_auto_outlined, size: 18),
                            ),
                            ButtonSegment(
                              value: ThemeMode.light,
                              label: Text('Light'),
                              icon: Icon(Icons.light_mode_outlined, size: 18),
                            ),
                            ButtonSegment(
                              value: ThemeMode.dark,
                              label: Text('Dark'),
                              icon: Icon(Icons.dark_mode_outlined, size: 18),
                            ),
                          ],
                          selected: {settings.themeMode},
                          onSelectionChanged: (sel) =>
                              notifier.setThemeMode(sel.first),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              _SectionHeader('Export Defaults', theme),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.folder_outlined),
                      title: const Text('Default output directory'),
                      subtitle: Text(
                        settings.defaultOutputDir ??
                            'Ask on export (recommended)',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (settings.defaultOutputDir != null)
                            IconButton(
                              tooltip: 'Clear default folder',
                              icon: const Icon(Icons.clear),
                              onPressed: () =>
                                  notifier.setDefaultOutputDir(null),
                            ),
                          OutlinedButton(
                            onPressed: () async {
                              final dir = await ref
                                  .read(fileAccessServiceProvider)
                                  .pickOutputDirectory();
                              if (dir != null) {
                                await notifier.setDefaultOutputDir(dir);
                              }
                            },
                            child: const Text('Choose'),
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.image_outlined),
                      title: const Text('Default image export format'),
                      trailing: DropdownButton<ImageExportFormat>(
                        value: settings.defaultImageFormat,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final f in ImageExportFormat.values)
                            DropdownMenuItem(value: f, child: Text(f.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) notifier.setDefaultImageFormat(v);
                        },
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.high_quality_outlined),
                      title: const Text('Default image export resolution'),
                      trailing: DropdownButton<int>(
                        value: settings.defaultImageDpi,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: 72, child: Text('72 DPI')),
                          DropdownMenuItem(value: 150, child: Text('150 DPI')),
                          DropdownMenuItem(value: 300, child: Text('300 DPI')),
                        ],
                        onChanged: (v) {
                          if (v != null) notifier.setDefaultImageDpi(v);
                        },
                      ),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: const Text('Default PDF page size'),
                      trailing: DropdownButton<TargetPageSize>(
                        value: settings.defaultPageSize,
                        underline: const SizedBox.shrink(),
                        items: [
                          for (final s in TargetPageSize.values)
                            DropdownMenuItem(value: s, child: Text(s.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) notifier.setDefaultPageSize(v);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              _SectionHeader('About', theme),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Image.asset(
                        'assets/icons/app_icon.png',
                        width: 36,
                        height: 36,
                      ),
                      title: const Text('PDF Karuvi (PDF கருவி)'),
                      subtitle: const Text(
                        'Organize. Convert. Done.\n100% offline — no uploads, no ads, no tracking.',
                      ),
                      isThreeLine: true,
                    ),
                    const Divider(),
                    const ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('Version'),
                      trailing: Text('v$appVersion'),
                    ),
                    const Divider(),
                    const ListTile(
                      leading: Icon(Icons.code_outlined),
                      title: Text('Source repository'),
                      subtitle: Text(repoUrl),
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.gavel_outlined),
                      title: const Text('Open-source licenses'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'PDF Karuvi (PDF கருவி)',
                        applicationVersion: 'v$appVersion',
                        applicationIcon: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Image.asset(
                            'assets/icons/app_icon.png',
                            width: 48,
                            height: 48,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, this.theme);

  final String title;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
