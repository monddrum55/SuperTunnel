import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config.dart';
import '../models/saved_session.dart';

class StorageException implements Exception {
  final String message;

  const StorageException(this.message);

  @override
  String toString() => message;
}

class StorageService {
  StorageService();

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  // ==========================================================
  // SAVE SESSION
  // ==========================================================

  Future<void> saveSession(SavedSession session) async {
    if (session.isExpired) {
      throw const StorageException('Cannot save an expired session.');
    }

    try {
      await _storage.write(
        key: AppConfig.sessionStorageKey,
        value: jsonEncode(session.toJson()),
      );
    } catch (_) {
      throw const StorageException(
        'Unable to save your login securely. '
        'Check your system keyring.',
      );
    }
  }

  // ==========================================================
  // READ SESSION
  // ==========================================================

  Future<SavedSession?> readSession() async {
    String? value;

    try {
      value = await _storage.read(key: AppConfig.sessionStorageKey);
    } catch (_) {
      throw const StorageException(
        'Unable to access the system keyring. '
        'Unlock your keyring and try again.',
      );
    }

    if (value == null) {
      return null;
    }

    try {
      final decoded = jsonDecode(value);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid session format.');
      }

      return SavedSession.fromJson(decoded);
    } on FormatException {
      await clearSession();

      return null;
    }
  }

  // ==========================================================
  // DELETE SESSION
  // ==========================================================

  Future<void> clearSession() async {
    try {
      await _storage.delete(key: AppConfig.sessionStorageKey);
    } catch (_) {
      throw const StorageException(
        'Unable to remove the saved login. '
        'Check your system keyring.',
      );
    }
  }
}
