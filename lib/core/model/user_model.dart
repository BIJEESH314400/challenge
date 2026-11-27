import 'package:equatable/equatable.dart';

/// The two roles from the brief.
enum UserRole {
  inspector,
  supervisor;

  String get label => this == UserRole.inspector ? 'Inspector' : 'Supervisor';

  /// Unknown values fall back to the least-privileged role.
  static UserRole fromString(String? value) {
    return value?.toLowerCase() == 'supervisor'
        ? UserRole.supervisor
        : UserRole.inspector;
  }
}

/// Logged-in user. Lives in core/ because many modules use it
/// (Home, Profile, inspection records, findings).
class UserModel extends Equatable {
  final String id;
  final String name;
  final String email;
  final UserRole role;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: UserRole.fromString(json['role']?.toString()),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role.name,
      };

  @override
  List<Object?> get props => [id, name, email, role];
}
