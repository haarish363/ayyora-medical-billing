import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/app_repository.dart';
import '../../state/app_state.dart';
import 'auth_widgets.dart';
import 'otp_screen.dart';

/// "New User Registration" screen from the Ayyora mockup. Sending the form
/// creates the store, emails a 6-digit OTP to the Gmail ID automatically and
/// opens the Verify Email OTP screen.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _medicalController = TextEditingController();
  final _userNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _licenseController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _medicalController.dispose();
    _userNameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _licenseController.dispose();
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
      final challenge = await context.read<AppState>().registerAccount(
            medicalName: _medicalController.text.trim(),
            userName: _userNameController.text.trim(),
            phone: _phoneController.text.trim(),
            email: _emailController.text.trim(),
            licenseNumber: _licenseController.text.trim(),
            password: _passwordController.text,
          );
      if (!mounted) return;
      setState(() => _submitting = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => OtpScreen(
            email: challenge.email,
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
      title: 'New User Registration',
      backKey: const ValueKey('register-back'),
      onBack: () => Navigator.of(context).maybePop(),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: StoreIllustration()),
            const SizedBox(height: 6),
            const AuthHeading(
              title: 'Create Your Ayyora Account',
              subtitle: 'Register your medical shop details to get started',
            ),
            const SizedBox(height: 20),
            AuthField(
              key: const ValueKey('register-medical-name'),
              controller: _medicalController,
              label: 'Medical Name',
              icon: Icons.storefront_rounded,
              required: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return 'Enter your medical name';
                if (text.length < 2) return 'Medical Name is too short';
                return null;
              },
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-user-name'),
              controller: _userNameController,
              label: 'User Name',
              icon: Icons.person_outline_rounded,
              required: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (value) {
                final text = (value ?? '').trim();
                if (text.isEmpty) return 'Enter your user name';
                if (text.length < 2) return 'User Name is too short';
                return null;
              },
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-phone'),
              controller: _phoneController,
              label: 'Phone Number',
              icon: Icons.phone_outlined,
              required: true,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s()\-]')),
              ],
              validator: validatePhoneField,
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-email'),
              controller: _emailController,
              label: 'Gmail ID',
              icon: Icons.mail_outline_rounded,
              required: true,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              validator: validateEmailField,
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-license'),
              controller: _licenseController,
              label: 'Shop License Number',
              icon: Icons.description_outlined,
              required: true,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.next,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter your shop license number'
                  : null,
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-password'),
              controller: _passwordController,
              label: 'Password',
              icon: Icons.lock_outline_rounded,
              required: true,
              obscure: true,
              toggleKey: const ValueKey('register-password-toggle'),
              textInputAction: TextInputAction.next,
              validator: validateNewPassword,
            ),
            const SizedBox(height: 12),
            AuthField(
              key: const ValueKey('register-confirm-password'),
              controller: _confirmController,
              label: 'Re-enter Password',
              icon: Icons.lock_outline_rounded,
              required: true,
              obscure: true,
              toggleKey: const ValueKey('register-confirm-toggle'),
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _submit(),
              validator: (value) {
                final text = value ?? '';
                if (text.isEmpty) return 'Re-enter your password';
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
              key: const ValueKey('register-submit'),
              label: 'Send OTP to Gmail',
              icon: Icons.send_rounded,
              loading: _submitting,
              onPressed: _submit,
            ),
            const SizedBox(height: 12),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.lock_outline_rounded,
                    size: 14, color: AuthColors.muted),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'A 6-digit OTP will be emailed to your Gmail ID',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AuthColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
