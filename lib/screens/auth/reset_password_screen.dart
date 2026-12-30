import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_repository.dart';
import '../../state/app_state.dart';
import 'auth_widgets.dart';

/// Final step of "Forgot Password?": set a new password after the OTP was
/// verified. On success every old session is revoked and the user is sent
/// back to the login screen.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({
    super.key,
    required this.email,
    required this.resetToken,
  });

  final String email;
  final String resetToken;

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<AppState>().resetPassword(
            email: widget.email,
            resetToken: widget.resetToken,
            password: _passwordController.text,
          );
      if (!mounted) return;
      // The ScaffoldMessenger lives above the Navigator, so the message stays
      // visible on the login screen after popping the reset flow.
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Password updated. Please login with your new password.',
            ),
          ),
        );
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthPageScaffold(
      title: 'Reset Password',
      backKey: const ValueKey('reset-back'),
      onBack: () => Navigator.of(context).maybePop(),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: ShieldIllustration(icon: Icons.key_rounded)),
            const SizedBox(height: 8),
            const AuthHeading(
              title: 'Create New Password',
              subtitle: 'Choose a strong password for your Ayyora account',
            ),
            const SizedBox(height: 6),
            Text(
              widget.email,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AuthColors.navy,
              ),
            ),
            const SizedBox(height: 20),
            AuthField(
              key: const ValueKey('reset-password'),
              controller: _passwordController,
              label: 'New Password',
              icon: Icons.lock_outline_rounded,
              required: true,
              obscure: true,
              toggleKey: const ValueKey('reset-password-toggle'),
              textInputAction: TextInputAction.next,
              validator: validateNewPassword,
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('reset-confirm-password'),
              controller: _confirmController,
              label: 'Re-enter New Password',
              icon: Icons.lock_outline_rounded,
              required: true,
              obscure: true,
              toggleKey: const ValueKey('reset-confirm-toggle'),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (value) {
                final text = value ?? '';
                if (text.isEmpty) return 'Re-enter your new password';
                if (text != _passwordController.text) {
                  return 'Passwords do not match';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              AuthErrorBanner(message: _error!),
            ],
            const SizedBox(height: 20),
            GradientButton(
              key: const ValueKey('reset-submit'),
              label: 'Update Password',
              icon: Icons.check_circle_outline_rounded,
              loading: _submitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}
