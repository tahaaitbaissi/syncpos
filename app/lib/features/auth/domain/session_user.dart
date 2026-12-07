/// Authenticated user cached for the offline session.
class SessionUser {
  const SessionUser({
    required this.id,
    required this.username,
    required this.fullName,
    required this.role,
    required this.active,
  });

  final int id;
  final String username;
  final String fullName;
  final String role;
  final bool active;

  bool get isCashier => role == 'ROLE_CASHIER';

  bool get isManager => role == 'ROLE_MANAGER';

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'full_name': fullName,
        'role': role,
        'active': active,
      };

  static SessionUser? fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return null;
    }
    final id = json['id'];
    final username = json['username'] as String?;
    final role = json['role'] as String?;
    if (id is! num || username == null || role == null) {
      return null;
    }
    return SessionUser(
      id: id.toInt(),
      username: username,
      fullName: json['full_name'] as String? ?? username,
      role: role,
      active: json['active'] as bool? ?? true,
    );
  }
}
