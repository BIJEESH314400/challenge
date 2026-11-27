import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/commonApiBloc/commonStateBloc.dart';
import '../../../core/config/config.dart';
import '../../../core/routes/app_navigation.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../bloc/login_cubit.dart';
import '../bloc/login_validation.dart';
import 'widgets/demo_access_buttons.dart';
import 'widgets/login_error_banner.dart';
import 'widgets/login_header.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, this.cubit});

  /// Optional injected cubit (tests). Normally created here.
  final LoginCubit? cubit;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<LoginCubit>(
      create: (_) => cubit ?? LoginCubit(),
      child: const _LoginView(),
    );
  }
}

class _LoginView extends StatefulWidget {
  const _LoginView();

  @override
  State<_LoginView> createState() => _LoginViewState();
}

class _LoginViewState extends State<_LoginView> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _submitted = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    // Rebuild for the live "domain verified" / "min 8 chars" hints,
    // and hide the old error banner once the user starts editing.
    setState(() {});
    context.read<LoginCubit>().clearError();
  }

  void _submit() {
    setState(() => _submitted = true);
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    context.read<LoginCubit>().login(
          email: _emailController.text,
          password: _passwordController.text,
        );
  }

  void _useDemo(String email, String password) {
    _emailController.text = email;
    _passwordController.text = password;
    _submit();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<LoginCubit, APIState>(
      // Side effect: navigate once login succeeds.
      listenWhen: (prev, curr) => curr is ApiSuccess,
      listener: (context, state) => AppNavigation.toHome(),
      builder: (context, state) {
        final bool isLoading = state is ApiLoading;
        final String? error = state is ApiFailure ? state.error : null;

        return Scaffold(
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 468),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      // At least screen height, so the Spacer pushes the demo
                      // buttons to the bottom; still scrolls with the keyboard.
                      constraints:
                          BoxConstraints(minHeight: constraints.maxHeight),
                      child: IntrinsicHeight(
                        child: _buildForm(context, isLoading, error),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildForm(BuildContext context, bool isLoading, String? error) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool domainVerified =
        LoginValidation.isFleetDomain(_emailController.text);
    final bool passwordLengthMet = _passwordController.text.length >=
        LoginValidation.minPasswordLength;

    final OutlineInputBorder verifiedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(color: AppColors.pass, width: 1.2),
    );

    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 40),
          const LoginHeader(),
          const SizedBox(height: 40),

          // Email
          const _FieldLabel('Email'),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('email_field'),
            controller: _emailController,
            enabled: !isLoading,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            validator: LoginValidation.email,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'name@company.io',
              prefixIcon: const Icon(Icons.mail_outline_rounded, size: 20),
              suffixIcon: domainVerified
                  ? const Icon(Icons.check_circle_rounded,
                      color: AppColors.pass, size: 20)
                  : null,
              enabledBorder: domainVerified ? verifiedBorder : null,
              focusedBorder: domainVerified ? verifiedBorder : null,
            ),
          ),
          if (domainVerified) ...[
            const SizedBox(height: 6),
            const Row(
              children: [
                Icon(Icons.check_circle_rounded,
                    size: 15, color: AppColors.pass),
                SizedBox(width: 6),
                Text(
                  'Valid fleet domain verified',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
          const SizedBox(height: 18),

          // Password
          const _FieldLabel('Password'),
          const SizedBox(height: 8),
          TextFormField(
            key: const Key('password_field'),
            controller: _passwordController,
            enabled: !isLoading,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            validator: LoginValidation.password,
            onChanged: _onChanged,
            onFieldSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: 'Enter your password',
              prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
              suffixIcon: IconButton(
                tooltip: _obscurePassword ? 'Show password' : 'Hide password',
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Minimum ${LoginValidation.minPasswordLength} characters',
            style: TextStyle(
              fontSize: 12,
              color: passwordLengthMet
                  ? AppColors.pass
                  : scheme.onSurfaceVariant,
            ),
          ),

          // Error banner (only in ApiFailure state)
          if (error != null) ...[
            const SizedBox(height: 16),
            LoginErrorBanner(message: error),
          ],
          const SizedBox(height: 20),

          // Sign in
          SizedBox(
            height: 50,
            child: FilledButton(
              key: const Key('sign_in_button'),
              onPressed: isLoading ? null : _submit,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                disabledBackgroundColor: scheme.primary.withValues(alpha: 0.7),
                shape: const StadiumBorder(),
                textStyle:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              child: isLoading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: scheme.onPrimary,
                      ),
                    )
                  : const Text('Sign In'),
            ),
          ),

          const Spacer(),
          const SizedBox(height: 32),
          DemoAccessButtons(
            enabled: !isLoading,
            onInspector: () => _useDemo(
              Config.demoInspectorEmail,
              Config.demoInspectorPassword,
            ),
            onSupervisor: () => _useDemo(
              Config.demoSupervisorEmail,
              Config.demoSupervisorPassword,
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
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
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}
