import 'api_service.dart';

abstract class VpnService {
  Future<void> connect(VpnSession session);

  Future<void> disconnect();

  Future<bool> isConnected();
}

class VpnException implements Exception {
  final String message;

  VpnException(this.message);

  @override
  String toString() => message;
}
