import 'package:flutter/material.dart';

import '../auth_service.dart';
import '../core/app_theme.dart';
import '../login.dart';
import '../state/app_state.dart';
import '../widgets/common_widgets.dart';
import '../widgets/auth_layout.dart';

class EmailVerificationScreen extends StatefulWidget {
  const EmailVerificationScreen({super.key, this.initialMessage});

  final String? initialMessage;

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _message = widget.initialMessage;
    _messageIsError = widget.initialMessage != null;
  }

  Future<void> _resend() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await AuthServiceScope.of(context).sendEmailVerification();
      if (!mounted) return;
      setState(() {
        _message =
            'A new verification email was sent. Check your inbox and spam folder.';
        _messageIsError = false;
      });
    } on AuthFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Unable to resend the verification email. Please try again.';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkVerification() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final user = await AuthServiceScope.of(context).reloadCurrentUser();
      if (!mounted) return;
      if (user == null) {
        await _returnToLogin(
          'Your sign-in session ended. Please sign in again.',
        );
        return;
      }
      if (!user.emailVerified) {
        setState(() {
          _message =
              'Your email is not verified yet. Open the link in your email, then try again.';
          _messageIsError = true;
        });
        return;
      }
      Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
    } on AuthFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Unable to check verification right now. Please try again.';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useAnotherAccount() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AuthServiceScope.of(context).signOut();
      if (!mounted) return;
      AppStateScope.of(context, listen: false).clearAuthenticatedUser();
      await _returnToLogin();
    } on AuthFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Unable to sign out right now. Please try again.';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _returnToLogin([String? message]) async {
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => LoginScreen(initialMessage: message),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthServiceScope.of(context).currentUser;
    final email = user?.email.trim();
    return AuthLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeader(
            title: 'Verify your email',
            subtitle: 'One more step before you start your rehearsal.',
          ),
          const SizedBox(height: 20),
          AuthFormSurface(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: primaryBlue.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.mark_email_unread_outlined,
                      size: 30,
                      color: primaryBlue,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Check your inbox',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: navy,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  email == null || email.isEmpty
                      ? 'Open your Firebase email verification link.'
                      : 'Open the verification link for $email.',
                  style: const TextStyle(height: 1.45),
                ),
                const SizedBox(height: 6),
                const Text(
                  'If you cannot find the email, check your spam folder or resend it below.',
                  style: TextStyle(color: mutedText, height: 1.4),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  key: const Key('check_email_verification'),
                  onPressed: _busy ? null : _checkVerification,
                  icon: _busy && !MediaQuery.disableAnimationsOf(context)
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.verified_outlined),
                  label: const Text("I've Verified My Email"),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  key: const Key('resend_verification_email'),
                  onPressed: _busy ? null : _resend,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Resend Email'),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 8),
                  Semantics(
                    liveRegion: true,
                    child: InfoBanner(
                      key: const Key('verification_message'),
                      icon: _messageIsError
                          ? Icons.info_outline
                          : Icons.check_circle_outline,
                      title: _messageIsError
                          ? 'Verification notice'
                          : 'Email sent',
                      message: _message!,
                      color: _messageIsError ? errorRed : successGreen,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            key: const Key('verification_sign_out'),
            onPressed: _busy ? null : _useAnotherAccount,
            child: const Text('Use another account'),
          ),
        ],
      ),
    );
  }
}
