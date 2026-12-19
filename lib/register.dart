import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'screens/email_verification_screen.dart';
import 'state/app_state.dart';
import 'widgets/auth_layout.dart';
import 'core/app_theme.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _middleNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isPasswordHidden = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _firstNameController.dispose();
    _middleNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitRegistration() async {
    if (_isLoading || !_formKey.currentState!.validate()) return;

    final firstName = _firstNameController.text.trim();
    final middleName = _middleNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (password != confirmPassword) {
      _showErrorSnackBar('Passwords do not match.');
      return;
    }

    final auth = AuthServiceScope.of(context);
    final appState = AppStateScope.of(context, listen: false);
    FocusScope.of(context).unfocus();
    setState(() => _isLoading = true);
    try {
      final displayName = [
        firstName,
        if (middleName.isNotEmpty) middleName,
        lastName,
      ].join(' ');
      final user = await auth.register(
        email: email,
        password: password,
        displayName: displayName,
      );

      String? warning;
      try {
        await appState.activateAuthenticatedUser(
          userId: user.uid,
          email: user.email,
          displayName: displayName,
          firstName: firstName,
          middleName: middleName.isEmpty ? null : middleName,
          lastName: lastName,
        );
      } catch (_) {
        warning =
            'Your Firebase account was created, but the local profile could not be prepared. Retry after verifying your email.';
      }

      try {
        await auth.sendEmailVerification();
      } on AuthFailure catch (error) {
        warning = error.message;
      } catch (_) {
        warning =
            'Your account was created, but the verification email could not be sent. Use Resend Email on the next screen.';
      }
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
          builder: (_) => EmailVerificationScreen(initialMessage: warning),
        ),
        (route) => false,
      );
    } on AuthFailure catch (error) {
      if (mounted) _showErrorSnackBar(error.message);
    } catch (_) {
      if (mounted) {
        _showErrorSnackBar(
          'Unable to create the account right now. Check your connection and try again.',
        );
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
    return AuthLayout(
      appBar: AppBar(title: const Text('Register Account')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeader(
            title: 'Create your account',
            subtitle:
                'Set up your profile to start rehearsing and track your progress.',
          ),
          const SizedBox(height: 20),
          AuthFormSurface(
            child: AutofillGroup(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const Key('register_first_name'),
                      controller: _firstNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.givenName],
                      decoration: const InputDecoration(
                        labelText: 'First Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your first name.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('register_middle_name'),
                      controller: _middleNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.middleName],
                      decoration: const InputDecoration(
                        labelText: 'Middle Name (Optional)',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('register_last_name'),
                      controller: _lastNameController,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.familyName],
                      decoration: const InputDecoration(
                        labelText: 'Last Name',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter your last name.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('register_email'),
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
                      key: const Key('register_password'),
                      controller: _passwordController,
                      obscureText: _isPasswordHidden,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText: 'At least 6 characters',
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
                        if (value.length < 6) {
                          return 'Password must be at least 6 characters.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('register_confirm_password'),
                      controller: _confirmPasswordController,
                      obscureText: _isPasswordHidden,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _submitRegistration(),
                      decoration: const InputDecoration(
                        labelText: 'Confirm Password',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please confirm your password.';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),
                    AuthSubmitButton(
                      label: 'Create Account',
                      busy: _isLoading,
                      onPressed: _submitRegistration,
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
                : () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacementNamed('/login');
                    }
                  },
            child: const Text('Already have an account? Sign in'),
          ),
        ],
      ),
    );
  }
}
