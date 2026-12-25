class SavedSession {
  final String username;

  final String accessToken;

  final DateTime expiresAt;

  const SavedSession({
    required this.username,
    required this.accessToken,
    required this.expiresAt,
  });

  bool get isExpired {
    return !DateTime.now().isBefore(expiresAt);
  }

  Duration get remainingTime {
    final remaining = expiresAt.difference(DateTime.now());

    if (remaining.isNegative) {
      return Duration.zero;
    }

    return remaining;
  }

  Map<String, dynamic> toJson() {
    return {
      'username': username,
      'access_token': accessToken,
      'expires_at': expiresAt.millisecondsSinceEpoch ~/ 1000,
    };
  }

  factory SavedSession.fromJson(Map<String, dynamic> json) {
    final username = json['username'];

    final accessToken = json['access_token'];

    final expiresAt = json['expires_at'];

    if (username is! String ||
        username.isEmpty ||
        accessToken is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(accessToken) ||
        expiresAt is! int ||
        expiresAt <= 0 ||
        expiresAt > 8640000000000) {
      throw const FormatException('Invalid stored authentication session.');
    }

    return SavedSession(
      username: username,
      accessToken: accessToken,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(
        expiresAt * 1000,
        isUtc: true,
      ),
    );
  }
}
