import 'dart:async';

import 'package:flutter/services.dart';

import 'api_service.dart';
import 'vpn_service.dart';

import '../config/app_features.dart';

class MacOSVpnService implements VpnService {
  static const MethodChannel _channel = MethodChannel(
    'net.supertunnel.client/vpn',
  );

  bool _connecting = false;

  // ==========================================================
  // CONNECT
  // ==========================================================

  @override
  Future<void> connect(VpnSession session) async {
    if (!AppFeatures.vpnEnabled) {
      throw UnsupportedError(AppFeatures.vpnUnavailableMessage);
    }

    if (_connecting) {
      throw VpnException('A VPN connection is already in progress.');
    }

    if (session.expiresAt.isBefore(DateTime.now())) {
      throw VpnException('VPN session has expired.');
    }

    if (!RegExp(r'^[a-z0-9-]+\.supertunnel\.net$').hasMatch(session.hostname)) {
      throw VpnException('Invalid VPN server hostname.');
    }

    if (session.hostname != session.remoteId) {
      throw VpnException('VPN server identity mismatch.');
    }

    if (!RegExp(r'^st-[a-f0-9]{32}$').hasMatch(session.username)) {
      throw VpnException('Invalid temporary VPN username.');
    }

    if (!RegExp(r'^[a-f0-9]{48}$').hasMatch(session.password)) {
      throw VpnException('Invalid temporary VPN password.');
    }

    _connecting = true;

    try {
      await _channel.invokeMethod<void>('connect', {
        'hostname': session.hostname,
        'remoteId': session.remoteId,
        'username': session.username,
        'password': session.password,
      });
    } on PlatformException catch (e) {
      throw VpnException(e.message ?? 'Unable to connect to the VPN.');
    } on MissingPluginException {
      throw VpnException('macOS VPN integration is unavailable.');
    } finally {
      _connecting = false;
    }
  }

  // ==========================================================
  // DISCONNECT
  // ==========================================================

  @override
  Future<void> disconnect() async {
    if (!AppFeatures.vpnEnabled) {
      return;
    }
    try {
      await _channel
          .invokeMethod<void>('disconnect')
          .timeout(const Duration(seconds: 30));
    } on PlatformException catch (e) {
      throw VpnException(e.message ?? 'Unable to disconnect the VPN.');
    } on TimeoutException {
      throw VpnException('VPN disconnection timed out.');
    }
  }

  // ==========================================================
  // CONNECTION STATUS
  // ==========================================================

  @override
  Future<bool> isConnected() async {
    if (!AppFeatures.vpnEnabled) {
      return false;
    }
    try {
      final status = await _channel
          .invokeMethod<String>('status')
          .timeout(const Duration(seconds: 10));

      return status == 'connected' || status == 'reasserting';
    } on PlatformException catch (e) {
      throw VpnException(e.message ?? 'Unable to read VPN status.');
    } on TimeoutException {
      throw VpnException('VPN status request timed out.');
    }
  }
}
