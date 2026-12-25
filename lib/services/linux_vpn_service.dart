import 'dart:async';
import 'dart:io';

import '../config.dart';
import 'api_service.dart';
import 'vpn_service.dart';

class LinuxVpnService implements VpnService {
  String? _uuid;

  Future<ProcessResult> _run(List<String> arguments) async {
    return Process.run(
      '/usr/bin/nmcli',
      arguments,
      environment: {'LC_ALL': 'C'},
    ).timeout(AppConfig.vpnTimeout + const Duration(seconds: 10));
  }

  @override
  Future<void> connect(VpnSession session) async {
    if (!await File('/usr/bin/nmcli').exists()) {
      throw VpnException('NetworkManager is not installed.');
    }

    if (!await File(AppConfig.linuxCertificate).exists()) {
      throw VpnException('Trusted VPN certificate is unavailable.');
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
      throw VpnException('Invalid temporary VPN credential.');
    }

    if (session.expiresAt.isBefore(DateTime.now())) {
      throw VpnException('VPN session has expired.');
    }

    if (_uuid != null) {
      await disconnect();
    }

    final uuid = (await File(
      '/proc/sys/kernel/random/uuid',
    ).readAsString()).trim();

    final username = Platform.environment['USER'];

    if (username == null || username.isEmpty) {
      throw VpnException('Unable to identify local user.');
    }

    final vpnData = [
      'address=${session.hostname}',
      'certificate=${AppConfig.linuxCertificate}',
      'method=eap',
      'user=${session.username}',
      'virtual=yes',
      'encap=yes',
      'ipcomp=no',
      'proposal=no',
      'password-flags=2',
    ].join(',');

    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'supertunnel-',
    );

    try {
      final permissions = await Process.run('/usr/bin/chmod', [
        '700',
        temporaryDirectory.path,
      ]);

      if (permissions.exitCode != 0) {
        throw VpnException('Cannot secure temporary credentials.');
      }

      final passwordFile = File('${temporaryDirectory.path}/vpn-password');

      await passwordFile.writeAsString(
        'vpn.secrets.password:${session.password}\n',
        flush: true,
      );

      final filePermissions = await Process.run('/usr/bin/chmod', [
        '600',
        passwordFile.path,
      ]);

      if (filePermissions.exitCode != 0) {
        throw VpnException('Cannot secure VPN password.');
      }

      final create = await _run([
        'connection',
        'add',
        'save',
        'no',
        'type',
        'vpn',
        'vpn-type',
        'strongswan',
        'con-name',
        'SuperTunnel-${uuid.substring(0, 8)}',
        'ifname',
        '*',
        'connection.uuid',
        uuid,
        'connection.autoconnect',
        'no',
        'connection.permissions',
        'user:$username',
        'vpn.data',
        vpnData,
        'ipv4.method',
        'auto',
        'ipv4.never-default',
        'no',
        'ipv4.ignore-auto-dns',
        'no',
        'ipv4.dns-priority',
        '-50',
        'ipv6.method',
        'disabled',
      ]);

      if (create.exitCode != 0) {
        throw VpnException(
          'Cannot create the VPN profile. '
          'Check NetworkManager permissions.',
        );
      }

      _uuid = uuid;

      final result = await _run([
        '--wait',
        '60',
        'connection',
        'up',
        'uuid',
        uuid,
        'passwd-file',
        passwordFile.path,
      ]);

      if (result.exitCode != 0) {
        throw VpnException(
          'VPN connection failed. '
          'Check NetworkManager logs.',
        );
      }

      if (!await isConnected()) {
        throw VpnException('VPN activation could not be confirmed.');
      }
    } catch (_) {
      try {
        await disconnect();
      } catch (_) {}

      rethrow;
    } finally {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    }
  }

  @override
  Future<void> disconnect() async {
    final uuid = _uuid;

    if (uuid == null) return;

    if (await isConnected()) {
      final result = await _run([
        '--wait',
        '20',
        'connection',
        'down',
        'uuid',
        uuid,
      ]);

      if (result.exitCode != 0) {
        throw VpnException('Unable to disconnect the VPN.');
      }
    }

    final result = await _run(['connection', 'delete', 'uuid', uuid]);

    if (result.exitCode != 0) {
      final profiles = await _run(['-t', '-f', 'UUID', 'connection', 'show']);

      if (profiles.exitCode != 0 ||
          profiles.stdout.toString().split('\n').contains(uuid)) {
        throw VpnException('Unable to remove the temporary profile.');
      }
    }

    _uuid = null;
  }

  @override
  Future<bool> isConnected() async {
    final uuid = _uuid;

    if (uuid == null) return false;

    final result = await _run([
      '-t',
      '-f',
      'UUID',
      'connection',
      'show',
      '--active',
    ]);

    if (result.exitCode != 0) {
      throw VpnException('Cannot read VPN connection status.');
    }

    return result.stdout.toString().split('\n').contains(uuid);
  }
}
