import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages job-scoped temporary directories with guaranteed cleanup
/// and startup sweeping of orphaned folders from prior crashes.
class TempFileManager {
  TempFileManager({Future<Directory> Function()? baseDirProvider})
    : _baseDirProvider = baseDirProvider ?? getTemporaryDirectory;

  static const String _rootFolderName = 'pdf_karuvi_jobs';
  static const String _jobPrefix = 'job_';
  final Future<Directory> Function() _baseDirProvider;
  int _counter = 0;

  Future<Directory> _rootDir() async {
    final base = await _baseDirProvider();
    final root = Directory(p.join(base.path, _rootFolderName));
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    return root;
  }

  /// Creates an isolated temporary directory for one export or session.
  Future<Directory> createJobDir({String tag = 'op'}) async {
    final root = await _rootDir();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final id = '$_jobPrefix${tag}_${stamp}_${++_counter}';
    final dir = Directory(p.join(root.path, id));
    await dir.create(recursive: true);
    return dir;
  }

  /// Executes [action] inside an isolated job directory and deletes the
  /// directory afterward regardless of success, error, or cancellation.
  Future<T> withJobDir<T>(
    Future<T> Function(Directory dir) action, {
    String tag = 'op',
  }) async {
    final dir = await createJobDir(tag: tag);
    try {
      return await action(dir);
    } finally {
      await safeDeleteDir(dir);
    }
  }

  /// Safely deletes a directory if it exists, ignoring transient errors.
  Future<void> safeDeleteDir(Directory dir) async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best-effort cleanup; next startup sweep will retry.
    }
  }

  /// Removes orphaned job directories left behind by a terminated session.
  Future<int> sweepOrphanedDirs() async {
    var removed = 0;
    try {
      final base = await _baseDirProvider();
      final root = Directory(p.join(base.path, _rootFolderName));
      if (!await root.exists()) return 0;
      await for (final entity in root.list(followLinks: false)) {
        if (entity is Directory &&
            p.basename(entity.path).startsWith(_jobPrefix)) {
          try {
            await entity.delete(recursive: true);
            removed++;
          } catch (_) {
            // Skip locked entries.
          }
        }
      }
    } catch (_) {
      // Non-fatal startup maintenance.
    }
    return removed;
  }
}
