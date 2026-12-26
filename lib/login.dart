import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'core/app_theme.dart';
import 'screens/email_verification_screen.dart';
import 'widgets/common_widgets.dart';
import 'widgets/auth_layout.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.initialMessage});

  final String? initialMessage;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isPasswordHidden = true;
  bool _isLoading = false;
  bool? _keepSignedIn;

  AuthService _auth(BuildContext context) =>
      AuthServiceScope.maybeOf(context) ?? const UnavailableAuthService();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _keepSignedIn ??= _auth(context).keepSignedIn;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    try {
      final user = await _auth(context).signIn(
        email: _emailController.text.trim(),
        password: _passwordController.text,
        keepSignedIn: _keepSignedIn ?? true,
      );
      if (!mounted) return;
      TextInput.finishAutofillContext(shouldSave: _keepSignedIn ?? true);
      if (!user.emailVerified) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => const EmailVerificationScreen(),
          ),
          (route) => false,
        );
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    } on AuthFailure catch (error) {
      if (mounted) _showErrorSnackBar(error.message);
    } catch (_) {
      if (mounted) {
        _showErrorSnackBar(
          'Unable to sign in right now. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _resetPassword() async {
    var resetEmail = _emailController.text;
    String? validationMessage;
    final email = await showDialog<String>(
      context: context,
      animationStyle: dialogMotion(context),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          scrollable: true,
          title: const Row(
            children: [
              SpeakSyncLogo(size: 36, showName: false),
              SizedBox(width: 12),
              Expanded(child: Text('Reset password')),
            ],
          ),
          content: TextFormField(
            key: const Key('password_reset_email'),
            initialValue: resetEmail,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            autofocus: true,
            onChanged: (value) => resetEmail = value,
            decoration: InputDecoration(
              labelText: 'Email Address',
              errorText: validationMessage,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('send_password_reset'),
              onPressed: () {
                final value = resetEmail.trim();
                if (!AuthService.isValidEmail(value)) {
                  setDialogState(
                    () => validationMessage =
                        'Please enter a valid email address.',
                  );
                  return;
                }
                Navigator.of(dialogContext).pop(value);
              },
              child: const Text('Send Reset Email'),
            ),
          ],
        ),
      ),
    );
    if (email == null || !mounted) return;
    setState(() => _isLoading = true);
    try {
      await _auth(context).sendPasswordResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'If an account exists for that email, Firebase sent password-reset instructions.',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } on AuthFailure catch (error) {
      if (mounted) _showErrorSnackBar(error.message);
    } catch (_) {
      if (mounted) {
        _showErrorSnackBar('Unable to request a password reset right now.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: errorRed,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = _auth(context);
    return AuthLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeader(
            title: 'Welcome back',
            subtitle: 'Sign in to continue your speech practice.',
          ),
          if (widget.initialMessage != null || !auth.isAvailable) ...[
            const SizedBox(height: 12),
            InfoBanner(
              key: const Key('authentication_unavailable'),
              icon: Icons.info_outline_rounded,
              title: 'Sign-in notice',
              message:
                  widget.initialMessage ??
                  auth.unavailableMessage ??
                  'Firebase Authentication is unavailable.',
              color: errorRed,
            ),
          ],
          const SizedBox(height: 20),
          AuthFormSurface(
            child: AutofillGroup(
              onDisposeAction: AutofillContextAction.cancel,
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('login_email'),
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Email Address',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your email address.';
                        }
                        if (!AuthService.isValidEmail(value)) {
                          return 'Please enter a valid email address.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('login_password'),
                      controller: _passwordController,
                      obscureText: _isPasswordHidden,
                      autofillHints: const [AutofillHints.password],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submitLogin(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: passwordVisibilityControl(
                          hidden: _isPasswordHidden,
                          onPressed: () => setState(
                            () => _isPasswordHidden = !_isPasswordHidden,
                          ),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your password.';
                        }
                        return null;
                      },
                    ),
                    CheckboxListTile(
                      key: const Key('keep_signed_in'),
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text('Keep me signed in'),
                      value: _keepSignedIn ?? true,
                      onChanged: _isLoading
                          ? null
                          : (value) =>
                                setState(() => _keepSignedIn = value ?? false),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const Key('forgot_password'),
                        onPressed: _isLoading ? null : _resetPassword,
                        child: const Text('Forgot password?'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    AuthSubmitButton(
                      label: 'Sign In',
                      busy: _isLoading,
                      onPressed: _submitLogin,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _isLoading
                ? null
                : () => Navigator.of(context).pushNamed('/register'),
            child: const Text('Create account'),
          ),
        ],
      ),
    );
  }
}
