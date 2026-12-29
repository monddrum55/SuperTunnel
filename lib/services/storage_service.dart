import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/saved_session.dart';

class StorageException implements Exception {
  final String message;

  const StorageException(this.message);

  @override
  String toString() => message;
}

class StorageService {
  StorageService();

  static const String _directoryName = 'SuperTunnel';

  static const String _fileName = 'session.json';

  // ==========================================================
  // STORAGE DIRECTORY
  // ==========================================================

  Future<Directory> _getStorageDirectory() async {
    final supportDirectory =
        await getApplicationSupportDirectory();

    final directory = Directory(
      '${supportDirectory.path}'
      '${Platform.pathSeparator}'
      '$_directoryName',
    );

    final type = await FileSystemEntity.type(
      directory.path,
      followLinks: false,
    );

    if (type == FileSystemEntityType.notFound) {
      await directory.create(recursive: true);
    } else if (type != FileSystemEntityType.directory) {
      throw const StorageException(
        'Invalid session storage directory.',
      );
    }

    await _setPermissions(directory.path, '700');

    return directory;
  }

  // ==========================================================
  // SESSION FILE
  // ==========================================================

  Future<File> _getSessionFile() async {
    final directory = await _getStorageDirectory();

    return File(
      '${directory.path}'
      '${Platform.pathSeparator}'
      '$_fileName',
    );
  }

  // ==========================================================
  // FILE PERMISSIONS
  // ==========================================================

  Future<void> _setPermissions(
    String path,
    String permissions,
  ) async {
    if (!Platform.isMacOS && !Platform.isLinux) {
      return;
    }

    final result = await Process.run(
      '/bin/chmod',
      [permissions, path],
    );

    if (result.exitCode != 0) {
      throw const StorageException(
        'Unable to configure session file permissions.',
      );
    }
  }

  // ==========================================================
  // SAVE SESSION
  // ==========================================================

  Future<void> saveSession(SavedSession session) async {
    if (session.isExpired) {
      throw const StorageException(
        'Cannot save an expired session.',
      );
    }

    Directory? temporaryDirectory;

    try {
      final directory = await _getStorageDirectory();

      final file = File(
        '${directory.path}'
        '${Platform.pathSeparator}'
        '$_fileName',
      );

      temporaryDirectory = await directory.createTemp(
        '.session-',
      );

      final temporaryFile = File(
        '${temporaryDirectory.path}'
        '${Platform.pathSeparator}'
        '$_fileName',
      );

      await temporaryFile.create(exclusive: true);

      await _setPermissions(temporaryFile.path, '600');

      final content = const JsonEncoder.withIndent('  ')
          .convert(session.toJson());

      await temporaryFile.writeAsString(
        content,
        encoding: utf8,
        flush: true,
      );

      // Replace the previous session only after writing succeeds.
      await temporaryFile.rename(file.path);
    } on StorageException {
      rethrow;
    } catch (_) {
      throw const StorageException(
        'Unable to save your login session.',
      );
    } finally {
      if (temporaryDirectory != null) {
        try {
          await temporaryDirectory.delete(recursive: true);
        } on FileSystemException {
          // A completed session write remains valid.
        }
      }
    }
  }

  // ==========================================================
  // READ SESSION
  // ==========================================================

  Future<SavedSession?> readSession() async {
    try {
      final file = await _getSessionFile();

      final type = await FileSystemEntity.type(
        file.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return null;
      }

      if (type != FileSystemEntityType.file) {
        throw const StorageException(
          'Invalid session file.',
        );
      }

      await _setPermissions(file.path, '600');

      if (await file.length() > 65536) {
        await clearSession();
        return null;
      }

      final content = await file.readAsString(
        encoding: utf8,
      );

      if (content.trim().isEmpty) {
        await clearSession();
        return null;
      }

      final decoded = jsonDecode(content);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Invalid session format.',
        );
      }

      final session = SavedSession.fromJson(decoded);

      if (session.isExpired) {
        await clearSession();
        return null;
      }

      return session;
    } on FormatException {
      await clearSession();
      return null;
    } on StorageException {
      rethrow;
    } catch (_) {
      throw const StorageException(
        'Unable to read your saved login session.',
      );
    }
  }

  // ==========================================================
  // DELETE SESSION
  // ==========================================================

  Future<void> clearSession() async {
    try {
      final file = await _getSessionFile();

      final type = await FileSystemEntity.type(
        file.path,
        followLinks: false,
      );

      if (type == FileSystemEntityType.notFound) {
        return;
      }

      if (type == FileSystemEntityType.link) {
        await Link(file.path).delete();
        return;
      }

      if (type != FileSystemEntityType.file) {
        throw const StorageException(
          'Invalid session storage entry.',
        );
      }

      await file.delete();
    } on StorageException {
      rethrow;
    } catch (_) {
      throw const StorageException(
        'Unable to remove your saved login session.',
      );
    }
  }

  // ==========================================================
  // STORAGE LOCATION
  // ==========================================================

  Future<String> getStoragePath() async {
    final file = await _getSessionFile();

    return file.path;
  }
}