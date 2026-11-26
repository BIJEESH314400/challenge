import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../widgets/marine_inspect_logo.dart';
import 'vessel_dashboard_screen.dart';

/// Authentication screen for marine surveyors and fleet supervisors.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  static final RegExp _emailPattern = RegExp(
    r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$',
  );
  static const List<String> _verifiedFleetDomains = [
    'marineinspect.io',
    'fleet.marineinspect.io',
  ];

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _hasSubmitted = false;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_onInputChanged);
    _passwordController.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _emailController
      ..removeListener(_onInputChanged)
      ..dispose();
    _passwordController
      ..removeListener(_onInputChanged)
      ..dispose();
    super.dispose();
  }

  bool get _isFleetEmailVerified {
    final String email = _emailController.text.trim().toLowerCase();
    if (!_emailPattern.hasMatch(email)) {
      return false;
    }
    final String domain = email.split('@').last;
    return _verifiedFleetDomains.contains(domain);
  }

  bool get _isPasswordLengthMet => _passwordController.text.length >= 8;

  String? _validateEmail(String? value) {
    final String email = (value ?? '').trim();
    if (email.isEmpty) {
      return 'Please enter your surveyor email';
    }
    if (!_emailPattern.hasMatch(email)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final String password = value ?? '';
    if (password.length < 8) {
      return 'Minimum 8 characters required';
    }
    return null;
  }

  void _navigateToDashboard({required String email, required String role}) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => VesselDashboardScreen(email: email, role: role),
      ),
    );
  }

  void _submitSignIn() {
    setState(() {
      _hasSubmitted = true;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    FocusScope.of(context).unfocus();
    final String email = _emailController.text.trim();
    final String role = email.toLowerCase().contains('supervisor')
        ? 'Fleet Supervisor'
        : 'Marine Inspector';
    _navigateToDashboard(email: email, role: role);
  }

  void _signInWithDemo({required String email, required String role}) {
    _emailController.text = email;
    _passwordController.text = 'MarineTwin#2026';
    FocusScope.of(context).unfocus();
    _navigateToDashboard(email: email, role: role);
  }

  @override
  Widget build(BuildContext context) {
    final bool isEmailValidFleet = _isFleetEmailVerified;
    final OutlineInputBorder verifiedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(
        color: AppColors.verifiedGreenBorder,
        width: 1.5,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                autovalidateMode: _hasSubmitted
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _LoginHeader(),
                    const SizedBox(height: 36),
                    const _FieldLabel('Surveyor Email'),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('email_field'),
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autocorrect: false,
                      validator: _validateEmail,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'arjun.menon@marineinspect.io',
                        hintStyle: const TextStyle(
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w400,
                        ),
                        fillColor: isEmailValidFleet
                            ? AppColors.surfaceWhite
                            : AppColors.surfaceInput,
                        prefixIcon: const Icon(
                          Icons.mail_outline_rounded,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                        suffixIcon: isEmailValidFleet
                            ? const Icon(
                                Icons.check_circle_rounded,
                                color: AppColors.verifiedGreen,
                                size: 22,
                              )
                            : null,
                        enabledBorder: isEmailValidFleet ? verifiedBorder : null,
                        focusedBorder: isEmailValidFleet ? verifiedBorder : null,
                      ),
                    ),
                    if (isEmailValidFleet) ...[
                      const SizedBox(height: 8),
                      const Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: AppColors.verifiedGreen,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Valid fleet domain verified',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.verifiedGreen,
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    const _FieldLabel('Password'),
                    const SizedBox(height: 8),
                    TextFormField(
                      key: const Key('password_field'),
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submitSignIn(),
                      validator: _validatePassword,
                      style: const TextStyle(
                        fontSize: 15,
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Enter your password',
                        hintStyle: const TextStyle(
                          color: AppColors.textMuted,
                          fontWeight: FontWeight.w400,
                        ),
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          key: const Key('toggle_password_visibility'),
                          tooltip: _obscurePassword
                              ? 'Show password'
                              : 'Hide password',
                          onPressed: () {
                            setState(() {
                              _obscurePassword = !_obscurePassword;
                            });
                          },
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            color: AppColors.textMuted,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Minimum 8 characters required',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: _isPasswordLengthMet
                            ? AppColors.verifiedGreen
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      height: 52,
                      child: ElevatedButton.icon(
                        key: const Key('sign_in_button'),
                        onPressed: _submitSignIn,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.marineButton,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(28),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        icon: const Icon(Icons.login_rounded, size: 20),
                        label: const Text('Sign In'),
                      ),
                    ),
                    const SizedBox(height: 36),
                    const Text(
                      'Quick Demo Access',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _DemoAccessButton(
                            key: const Key('inspector_demo_button'),
                            icon: Icons.manage_accounts_outlined,
                            iconColor: AppColors.marineButton,
                            label: 'Inspector Demo',
                            onPressed: () => _signInWithDemo(
                              email: 'arjun.menon@marineinspect.io',
                              role: 'Marine Inspector',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _DemoAccessButton(
                            key: const Key('supervisor_demo_button'),
                            icon: Icons.verified_user_outlined,
                            iconColor: AppColors.supervisorBlue,
                            label: 'Supervisor Demo',
                            onPressed: () => _signInWithDemo(
                              email: 'supervisor.rao@marineinspect.io',
                              role: 'Fleet Supervisor',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LoginHeader extends StatelessWidget {
  const _LoginHeader();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        MarineInspectLogo(
          size: 62,
          borderRadius: 16,
          backgroundColor: AppColors.marinePrimary,
        ),
        SizedBox(height: 16),
        Text(
          'MarineInspect 3D',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
            letterSpacing: -0.3,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Sign in to access vessel digital twins',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w400,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textLabel,
      ),
    );
  }
}

class _DemoAccessButton extends StatelessWidget {
  const _DemoAccessButton({
    super.key,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: AppColors.surfaceWhite,
        foregroundColor: AppColors.textPrimary,
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        side: const BorderSide(color: AppColors.borderSubtle),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 17, color: iconColor),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
