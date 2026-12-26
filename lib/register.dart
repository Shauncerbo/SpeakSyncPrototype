import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'auth_service.dart';
import 'screens/email_verification_screen.dart';
import 'state/app_state.dart';
import 'widgets/auth_layout.dart';
import 'core/app_theme.dart';
import 'services/password_policy.dart';
import 'widgets/privacy_policy_dialog.dart';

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
  bool _privacyAccepted = false;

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
        privacyAccepted: _privacyAccepted,
      );
      if (mounted) TextInput.finishAutofillContext(shouldSave: true);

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
        await appState.recordPrivacyAcceptance(user.uid, privacyPolicyVersion);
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
              onDisposeAction: AutofillContextAction.cancel,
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
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Password',
                        helperText:
                            'At least ${PasswordPolicy.minimumLength} characters',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: passwordVisibilityControl(
                          hidden: _isPasswordHidden,
                          onPressed: () => setState(
                            () => _isPasswordHidden = !_isPasswordHidden,
                          ),
                        ),
                      ),
                      validator: (value) =>
                          PasswordPolicy.registrationError(value ?? ''),
                    ),
                    const SizedBox(height: 8),
                    _PasswordStrengthIndicator(
                      password: _passwordController.text,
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
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        key: const Key('registration_privacy_policy'),
                        onPressed: _isLoading
                            ? null
                            : () => showPrivacyPolicy(
                                context,
                                registration: true,
                              ),
                        child: const Text('Read Privacy Policy'),
                      ),
                    ),
                    FormField<bool>(
                      initialValue: false,
                      validator: (accepted) => accepted == true
                          ? null
                          : 'Please accept the Privacy Policy before registering.',
                      builder: (field) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CheckboxListTile(
                            key: const Key('accept_privacy_policy'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: const Text(
                              'I have read and accept the Privacy Policy.',
                            ),
                            value: field.value ?? false,
                            onChanged: _isLoading
                                ? null
                                : (value) {
                                    field.didChange(value ?? false);
                                    _privacyAccepted = value ?? false;
                                  },
                          ),
                          if (field.hasError)
                            Text(
                              field.errorText!,
                              style: const TextStyle(
                                color: errorRed,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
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

class _PasswordStrengthIndicator extends StatelessWidget {
  const _PasswordStrengthIndicator({required this.password});
  final String password;
  @override
  Widget build(BuildContext context) {
    final strength = PasswordPolicy.strength(password);
    final color = switch (strength) {
      PasswordStrength.weak => errorRed,
      PasswordStrength.fair => warningOrange,
      PasswordStrength.strong => successGreen,
    };
    final label = switch (strength) {
      PasswordStrength.weak => 'Weak',
      PasswordStrength.fair => 'Fair',
      PasswordStrength.strong => 'Strong',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (password.isNotEmpty) ...[
          Text(
            'Estimated password strength: $label',
            key: const Key('password_strength'),
            style: TextStyle(
              color: statusTextColor(color),
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 5),
          ExcludeSemantics(
            child: LinearProgressIndicator(
              value: (strength.index + 1) / PasswordStrength.values.length,
              color: color,
              backgroundColor: surfaceBorder,
            ),
          ),
          const SizedBox(height: 6),
        ],
        const Text(
          'Use a longer, unique password or passphrase. Mix letters, numbers and symbols, and avoid common passwords.',
          style: TextStyle(color: mutedText, fontSize: 12, height: 1.35),
        ),
      ],
    );
  }
}
