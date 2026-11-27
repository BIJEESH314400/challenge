import '../../../core/config/config.dart';

/// Pure validation rules (no Flutter), so they are easy to unit test.
/// Returns an error message, or null when the value is valid
/// (the format TextFormField.validator expects).
class LoginValidation {
  LoginValidation._();

  static const int minPasswordLength = 8;

  static final RegExp _emailPattern =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

  static String? email(String? value) {
    final String email = (value ?? '').trim();
    if (email.isEmpty) return 'Please enter your email';
    if (!_emailPattern.hasMatch(email)) return 'Enter a valid email address';
    return null;
  }

  static String? password(String? value) {
    final String password = value ?? '';
    if (password.isEmpty) return 'Please enter your password';
    if (password.length < minPasswordLength) {
      return 'Minimum $minPasswordLength characters';
    }
    return null;
  }

  /// True when the email is valid AND belongs to a known fleet domain.
  static bool isFleetDomain(String value) {
    final String email = value.trim().toLowerCase();
    if (!_emailPattern.hasMatch(email)) return false;
    return Config.fleetDomains.contains(email.split('@').last);
  }
}
