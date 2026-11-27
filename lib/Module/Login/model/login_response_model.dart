import '../../../core/model/user_model.dart';

/// Parsed body of a successful `demo/login` response.
class LoginResponseModel {
  final String token;
  final UserModel user;

  const LoginResponseModel({required this.token, required this.user});

  factory LoginResponseModel.fromJson(Map<String, dynamic> json) {
    final String token = json['Token']?.toString() ?? '';
    if (token.isEmpty || json['User'] is! Map) {
      throw const FormatException('Missing token or user');
    }
    return LoginResponseModel(
      token: token,
      user: UserModel.fromJson(json['User'] as Map<String, dynamic>),
    );
  }
}
