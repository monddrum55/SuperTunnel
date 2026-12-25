import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/saved_session.dart';
import 'storage_service.dart';

// ============================================================
// API EXCEPTIONS
// ============================================================

class ApiException implements Exception {
  final String message;

  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

// ============================================================
// SESSION RESTORATION RESULT
// ============================================================

enum SessionRestoreResult {
  authenticated,
  noSession,
  expired,
  unavailable,
  storageError,
}

// ============================================================
// VPN LOCATION
// ============================================================

class VpnLocation {
  final String id;
  final String country;
  final String hostname;
  final String protocol;

  const VpnLocation({
    required this.id,
    required this.country,
    required this.hostname,
    required this.protocol,
  });

  factory VpnLocation.fromJson(Map<String, dynamic> json) {
    return VpnLocation(
      id: json['id'] as String,
      country: json['country'] as String,
      hostname: json['hostname'] as String,
      protocol: json['protocol'] as String,
    );
  }
}

// ============================================================
// TEMPORARY VPN SESSION
// ============================================================

class VpnSession {
  final String username;
  final String password;
  final String hostname;
  final String remoteId;
  final DateTime expiresAt;

  const VpnSession({
    required this.username,
    required this.password,
    required this.hostname,
    required this.remoteId,
    required this.expiresAt,
  });

  factory VpnSession.fromJson(Map<String, dynamic> json) {
    return VpnSession(
      username: json['username'] as String,
      password: json['password'] as String,
      hostname: json['hostname'] as String,
      remoteId: json['remote_id'] as String,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        (json['expires_at'] as int) * 1000,
        isUtc: true,
      ),
    );
  }
}

// ============================================================
// API SERVICE
// ============================================================

class ApiService {
  ApiService({StorageService? storage})
    : _storage = storage ?? StorageService();

  final StorageService _storage;

  SavedSession? _session;

  Timer? _expirationTimer;

  bool _rememberMe = false;

  String? _storageWarning;

  String? _restoreError;

  final ValueNotifier<bool> sessionExpired = ValueNotifier<bool>(false);

  // ==========================================================
  // GETTERS
  // ==========================================================

  String get username => _session?.username ?? '';

  String? get storageWarning => _storageWarning;

  String? get restoreError => _restoreError;

  bool get rememberMe => _rememberMe;

  bool get authenticated {
    return _session != null && !_session!.isExpired;
  }

  DateTime? get expiresAt => _session?.expiresAt;

  Duration get remainingTime {
    return _session?.remainingTime ?? Duration.zero;
  }

  // ==========================================================
  // SESSION MANAGEMENT
  // ==========================================================

  void _activateSession(SavedSession session, {required bool remember}) {
    _expirationTimer?.cancel();

    _session = session;

    _rememberMe = remember;

    sessionExpired.value = false;

    _expirationTimer = Timer(session.remainingTime, () {
      if (identical(_session, session)) {
        unawaited(_expireSession(session));
      }
    });
  }

  Future<void> _expireSession(SavedSession expected) async {
    if (!identical(_session, expected)) {
      return;
    }

    _expirationTimer?.cancel();

    _session = null;

    final persisted = _rememberMe;

    _rememberMe = false;

    if (persisted) {
      try {
        await _storage.clearSession();
      } on StorageException catch (e) {
        _storageWarning = e.message;
      }
    }

    if (_session == null) {
      sessionExpired.value = true;
    }
  }

  Future<void> discardSavedSession() async {
    await _storage.clearSession();

    _expirationTimer?.cancel();

    _session = null;

    _rememberMe = false;

    _storageWarning = null;

    sessionExpired.value = false;
  }

  // ==========================================================
  // HTTP REQUEST
  // ==========================================================

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
    String? overrideToken,
    Duration? timeout,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$path');

    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    final currentSession = _session;

    if (authenticated) {
      final token = overrideToken ?? currentSession?.accessToken;

      if (token == null) {
        throw ApiException('Please sign in again.', statusCode: 401);
      }

      if (overrideToken == null &&
          currentSession != null &&
          currentSession.isExpired) {
        await _expireSession(currentSession);

        throw ApiException('Your session has expired.', statusCode: 401);
      }

      headers['Authorization'] = 'Bearer $token';
    }

    final request = http.Request(method, uri)
      ..headers.addAll(headers)
      ..followRedirects = false;

    if (body != null) {
      request.body = jsonEncode(body);
    }

    final client = http.Client();

    try {
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout ?? AppConfig.apiTimeout);

      switch (response.statusCode) {
        case 200:
        case 201:
        case 202:
          final data = jsonDecode(response.body);

          if (data is! Map<String, dynamic>) {
            throw ApiException('Invalid response from SuperTunnel.');
          }

          return data;

        case 401:
          if (authenticated &&
              overrideToken == null &&
              currentSession != null) {
            await _expireSession(currentSession);
          }

          throw ApiException(
            authenticated
                ? 'Your session has expired.'
                : 'Incorrect username or password.',
            statusCode: 401,
          );

        case 403:
          throw ApiException('Access denied.', statusCode: 403);

        case 429:
          throw ApiException(
            'Too many requests. Try again later.',
            statusCode: 429,
          );

        case 503:
          throw ApiException(
            'VPN service is temporarily unavailable.',
            statusCode: 503,
          );

        default:
          throw ApiException(
            'Server error (${response.statusCode}).',
            statusCode: response.statusCode,
          );
      }
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw ApiException('Connection timed out. Please try again.');
    } on SocketException {
      throw ApiException('Unable to reach SuperTunnel.');
    } catch (_) {
      throw ApiException('Unable to communicate with SuperTunnel.');
    } finally {
      client.close();
    }
  }

  // ==========================================================
  // LOGIN
  // ==========================================================

  Future<void> login(
    String username,
    String password, {
    bool rememberMe = false,
  }) async {
    _storageWarning = null;

    _restoreError = null;

    final response = await _request(
      'POST',
      '/auth/login',
      authenticated: false,
      body: {'username': username, 'password': password},
    );

    final session = SavedSession.fromJson({
      'username': username,
      'access_token': response['access_token'],
      'expires_at': response['expires_at'],
    });

    if (session.isExpired) {
      throw ApiException('The server returned an expired session.');
    }

    final persist = rememberMe;

    try {
      if (persist) {
        await _storage.saveSession(session);
      } else {
        await _storage.clearSession();
      }
    } on StorageException catch (e) {
      _storageWarning = e.message;

      // Revoke the new token if the requested storage
      // operation cannot be completed.

      try {
        await _request(
          'POST',
          '/auth/logout',
          overrideToken: session.accessToken,
          timeout: const Duration(seconds: 5),
        );
      } catch (_) {}

      throw ApiException(e.message);
    }

    _activateSession(session, remember: persist);
  }

  // ==========================================================
  // AUTOMATIC SESSION RESTORATION
  // ==========================================================

  Future<SessionRestoreResult> restoreSession() async {
    _restoreError = null;
    _storageWarning = null;

    try {
      final saved = await _storage.readSession();

      if (saved == null) {
        return SessionRestoreResult.noSession;
      }

      if (saved.isExpired) {
        await _storage.clearSession();

        return SessionRestoreResult.expired;
      }

      final response = await _request(
        'GET',
        '/auth/me',
        overrideToken: saved.accessToken,
        timeout: AppConfig.restoreTimeout,
      );

      final serverUsername = response['username'];
      final serverExpiration = response['expires_at'];

      if (serverUsername is! String ||
          serverExpiration is! int ||
          serverUsername != saved.username) {
        _restoreError = 'Unable to validate your saved account.';

        return SessionRestoreResult.unavailable;
      }

      final restoredSession = SavedSession.fromJson({
        'username': serverUsername,
        'access_token': saved.accessToken,
        'expires_at': serverExpiration,
      });

      if (restoredSession.isExpired) {
        await _storage.clearSession();

        return SessionRestoreResult.expired;
      }

      if (restoredSession.expiresAt != saved.expiresAt) {
        await _storage.saveSession(restoredSession);
      }

      _activateSession(restoredSession, remember: true);

      return SessionRestoreResult.authenticated;
    } on StorageException catch (e) {
      _restoreError = e.message;

      return SessionRestoreResult.storageError;
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        try {
          await _storage.clearSession();

          return SessionRestoreResult.expired;
        } on StorageException catch (storageError) {
          _restoreError = storageError.message;

          return SessionRestoreResult.storageError;
        }
      }

      // Keep the saved token when the network or API
      // is temporarily unavailable.

      _restoreError = e.message;

      return SessionRestoreResult.unavailable;
    } catch (_) {
      _restoreError = 'Unable to restore your saved session.';

      return SessionRestoreResult.unavailable;
    }
  }

  // ==========================================================
  // CURRENT USER
  // ==========================================================

  Future<Map<String, dynamic>> currentUser() {
    return _request('GET', '/auth/me');
  }

  // ==========================================================
  // VPN LOCATIONS
  // ==========================================================

  Future<List<VpnLocation>> locations() async {
    final response = await _request('GET', '/locations');

    return (response['locations'] as List)
        .map((item) => VpnLocation.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  // ==========================================================
  // CREATE VPN SESSION
  // ==========================================================

  Future<VpnSession> createSession(String location) async {
    final response = await _request(
      'POST',
      '/vpn/session',
      body: {'location': location},
    );

    return VpnSession.fromJson(response);
  }

  // ==========================================================
  // REVOKE VPN SESSION
  // ==========================================================

  Future<void> revokeSession() async {
    if (_session == null) return;

    await _request('DELETE', '/vpn/session');
  }

  // ==========================================================
  // LOGOUT
  // ==========================================================

  Future<void> logout() async {
    final current = _session;

    _expirationTimer?.cancel();

    _storageWarning = null;

    _session = null;
    _rememberMe = false;

    sessionExpired.value = false;

    // Remove the local login even if the API is offline.

    try {
      await _storage.clearSession();
    } on StorageException catch (e) {
      _storageWarning = e.message;
    }

    if (current != null && !current.isExpired) {
      try {
        await _request(
          'POST',
          '/auth/logout',
          overrideToken: current.accessToken,
          timeout: const Duration(seconds: 8),
        );
      } on ApiException catch (e) {
        if (e.statusCode != 401) {
          _storageWarning ??=
              'Signed out locally. Server revocation '
              'could not be confirmed.';
        }
      }
    }
  }

  // ==========================================================
  // PUBLIC IP LOOKUP
  // ==========================================================

  Future<String> publicIp() async {
    if (Platform.isLinux) {
      try {
        final result = await Process.run('/usr/bin/curl', [
          '-4',
          '-fsS',
          '--connect-timeout',
          '5',
          '--max-time',
          '10',
          AppConfig.publicIpUrl,
        ]);

        final ip = result.stdout.toString().trim();

        if (result.exitCode == 0 && _isValidIPv4(ip)) {
          return ip;
        }
      } catch (_) {
        // Continue with the HTTP fallback.
      }
    }

    final endpoints = [AppConfig.publicIpUrl, 'https://ipv4.icanhazip.com'];

    for (final endpoint in endpoints) {
      final client = http.Client();

      try {
        final response = await client
            .get(Uri.parse(endpoint))
            .timeout(const Duration(seconds: 6));

        final ip = response.body.trim();

        if (response.statusCode == 200 && _isValidIPv4(ip)) {
          return ip;
        }
      } catch (_) {
        // Try the next endpoint.
      } finally {
        client.close();
      }
    }

    return 'Unavailable';
  }

  bool _isValidIPv4(String value) {
    final address = InternetAddress.tryParse(value);

    return address != null && address.type == InternetAddressType.IPv4;
  }

  // ==========================================================
  // CLEANUP
  // ==========================================================

  void dispose() {
    _expirationTimer?.cancel();

    sessionExpired.dispose();
  }
}
