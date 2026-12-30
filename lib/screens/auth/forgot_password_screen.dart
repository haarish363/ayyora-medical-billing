import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_repository.dart';
import '../../state/app_state.dart';
import 'auth_widgets.dart';
import 'otp_screen.dart';

/// Entry point of the "Forgot Password?" link: sends a reset OTP to the Gmail
/// ID registered with the store.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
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
      final challenge = await context.read<AppState>().forgotPassword(
            email: _emailController.text.trim(),
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => OtpScreen(
            email: challenge.email,
            purpose: 'reset',
            initialSeconds: challenge.expiresInSeconds,
            devCode: challenge.devCode,
          ),
        ),
      );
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
      title: 'Forgot Password',
      backKey: const ValueKey('forgot-back'),
      onBack: () => Navigator.of(context).maybePop(),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(
              child: ShieldIllustration(icon: Icons.lock_reset_rounded),
            ),
            const SizedBox(height: 8),
            const AuthHeading(
              title: 'Forgot Your Password?',
              subtitle:
                  'Enter your registered Gmail ID. We will email you a 6-digit OTP to reset your password.',
            ),
            const SizedBox(height: 22),
            AuthField(
              key: const ValueKey('forgot-email'),
              controller: _emailController,
              label: 'Gmail ID',
              icon: Icons.mail_outline_rounded,
              required: true,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: validateEmailField,
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              AuthErrorBanner(message: _error!),
            ],
            const SizedBox(height: 20),
            GradientButton(
              key: const ValueKey('forgot-submit'),
              label: 'Send OTP to Gmail',
              icon: Icons.send_rounded,
              loading: _submitting,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            Center(
              child: AuthLinkButton(
                key: const ValueKey('forgot-back-to-login'),
                label: 'Back to Login',
                onPressed: _submitting
                    ? null
                    : () => Navigator.of(context).maybePop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
