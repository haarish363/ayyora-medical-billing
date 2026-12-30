import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_repository.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/common.dart';
import 'auth_widgets.dart';
import 'forgot_password_screen.dart';
import 'otp_screen.dart';
import 'register_screen.dart';

/// Login screen matching the Ayyora mockup: blue hero with the brand, then a
/// rounded white sheet with Medical Name, Password, Remember Me, Forgot
/// Password?, Login and New User / Register.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _remember = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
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
      await context.read<AppState>().login(
            medicalName: _nameController.text.trim(),
            password: _passwordController.text,
            rememberMe: _remember,
          );
      // On success AppShell replaces this screen with the dashboard.
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.code == 'EMAIL_NOT_VERIFIED') {
        final email = (e.data['email'] ?? '').toString();
        if (email.isNotEmpty) {
          final seconds = asInt(e.data['otp_expires_in_seconds']);
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => OtpScreen(
                email: email,
                initialSeconds: seconds,
                autoResend: seconds <= 0,
              ),
            ),
          );
          return;
        }
      }
      setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openRegister() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const RegisterScreen()),
    );
  }

  Future<void> _openForgotPassword() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 920) return _buildWide(context);
          return _buildCompact(context);
        },
      ),
    );
  }

  Widget _buildCompact(BuildContext context) {
    final topPad = MediaQuery.paddingOf(context).top;
    final heroHeight = topPad + 300;
    final overlap = topPad + 232;
    return Stack(
      children: [
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: heroHeight,
          child: _LoginHero(topPadding: topPad),
        ),
        Positioned.fill(
          child: SingleChildScrollView(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                SizedBox(height: overlap),
                Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.vertical(
                      top: Radius.circular(32),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x1F0A3F8F),
                        blurRadius: 26,
                        offset: Offset(0, -6),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.fromLTRB(22, 28, 22, 34),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: _buildForm(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildWide(BuildContext context) {
    return Row(
      children: [
        const Expanded(flex: 46, child: _WideHero()),
        Expanded(
          flex: 54,
          child: Container(
            color: Colors.white,
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 40,
                  vertical: 36,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: _buildForm(),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthHeading(
            title: 'Login to Your Account',
            subtitle: 'Access your medical billing system',
          ),
          const SizedBox(height: 24),
          AuthField(
            key: const ValueKey('login-medical-name'),
            controller: _nameController,
            label: 'Medical Name',
            icon: Icons.storefront_rounded,
            textInputAction: TextInputAction.next,
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Enter your medical name'
                : null,
          ),
          const SizedBox(height: 14),
          AuthField(
            key: const ValueKey('login-password'),
            controller: _passwordController,
            label: 'Password',
            icon: Icons.lock_outline_rounded,
            obscure: true,
            toggleKey: const ValueKey('login-password-toggle'),
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            validator: (value) =>
                (value ?? '').isEmpty ? 'Enter your password' : null,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              CheckboxTheme(
                data: CheckboxThemeData(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                  side: const BorderSide(
                    color: Color(0xFF9FBEE3),
                    width: 1.5,
                  ),
                  fillColor: WidgetStateProperty.resolveWith((states) {
                    if (states.contains(WidgetState.selected)) {
                      return AuthColors.bright;
                    }
                    return Colors.white;
                  }),
                  checkColor: const WidgetStatePropertyAll(Colors.white),
                ),
                child: Checkbox(
                  key: const ValueKey('login-remember'),
                  value: _remember,
                  onChanged: (value) =>
                      setState(() => _remember = value ?? false),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              const SizedBox(width: 2),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _remember = !_remember),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Remember Me',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AuthColors.navy,
                      ),
                    ),
                  ),
                ),
              ),
              AuthLinkButton(
                key: const ValueKey('login-forgot'),
                label: 'Forgot Password?',
                fontSize: 13,
                onPressed: _submitting ? null : _openForgotPassword,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            AuthErrorBanner(message: _error!),
          ],
          const SizedBox(height: 16),
          GradientButton(
            key: const ValueKey('login-submit'),
            label: 'Login',
            icon: Icons.login_rounded,
            loading: _submitting,
            onPressed: _submit,
          ),
          const SizedBox(height: 20),
          const _OrDivider(),
          const SizedBox(height: 16),
          const Text(
            'New to Ayyora?',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AuthColors.navy,
            ),
          ),
          const SizedBox(height: 12),
          AuthOutlineButton(
            key: const ValueKey('login-register'),
            label: 'New User / Register',
            icon: Icons.person_add_alt_1_rounded,
            onPressed: _submitting ? null : _openRegister,
          ),
        ],
      ),
    );
  }
}

class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: Color(0xFFD5E3F5), height: 1)),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'OR',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: AuthColors.muted,
              letterSpacing: 0.8,
            ),
          ),
        ),
        Expanded(child: Divider(color: Color(0xFFD5E3F5), height: 1)),
      ],
    );
  }
}

class _LoginHero extends StatelessWidget {
  const _LoginHero({required this.topPadding});

  final double topPadding;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AuthColors.heroGradient),
      child: Stack(
        children: [
          const Positioned(
            top: -70,
            right: -50,
            child: _Glow(size: 230, opacity: 0.10),
          ),
          const Positioned(
            bottom: 20,
            left: -60,
            child: _Glow(size: 190, opacity: 0.08),
          ),
          const Positioned(
            left: -16,
            top: 96,
            child: _FadedMedIcon(
              icon: Icons.medication_rounded,
              size: 92,
              angle: -0.24,
            ),
          ),
          const Positioned(
            right: -14,
            top: 112,
            child: _FadedMedIcon(
              icon: Icons.local_pharmacy_rounded,
              size: 88,
              angle: 0.22,
            ),
          ),
          const Positioned(
            left: 22,
            bottom: 76,
            child: _FadedMedIcon(
              icon: Icons.health_and_safety_outlined,
              size: 42,
              angle: -0.12,
            ),
          ),
          const Positioned(
            right: 26,
            bottom: 84,
            child: _FadedMedIcon(
              icon: Icons.vaccines_outlined,
              size: 44,
              angle: 0.16,
            ),
          ),
          Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: topPadding + 18),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BrandLogo(size: 74),
                  SizedBox(height: 10),
                  Text(
                    'Ayyora',
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      letterSpacing: -1.1,
                      height: 1.05,
                      shadows: [
                        Shadow(
                          color: Color(0x40000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Medical Billing Application',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      color: Color(0xEBFFFFFF),
                      letterSpacing: 0.25,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WideHero extends StatelessWidget {
  const _WideHero();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AuthColors.heroGradient),
      child: Stack(
        children: [
          const Positioned(
            top: -100,
            right: -80,
            child: _Glow(size: 320, opacity: 0.10),
          ),
          const Positioned(
            bottom: -80,
            left: -90,
            child: _Glow(size: 300, opacity: 0.08),
          ),
          const Positioned(
            left: 28,
            top: 60,
            child: _FadedMedIcon(
              icon: Icons.medication_rounded,
              size: 130,
              angle: -0.22,
            ),
          ),
          const Positioned(
            right: 30,
            bottom: 70,
            child: _FadedMedIcon(
              icon: Icons.local_pharmacy_rounded,
              size: 130,
              angle: 0.2,
            ),
          ),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    BrandLogo(size: 96),
                    SizedBox(height: 18),
                    Text(
                      'Ayyora',
                      style: TextStyle(
                        fontSize: 54,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -1.6,
                        height: 1.05,
                        shadows: [
                          Shadow(
                            color: Color(0x40000000),
                            blurRadius: 16,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Medical Billing Application',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: Color(0xEBFFFFFF),
                        letterSpacing: 0.3,
                      ),
                    ),
                    SizedBox(height: 30),
                    _HeroHighlight(
                      icon: Icons.storefront_rounded,
                      text: 'One account for every medical store',
                    ),
                    SizedBox(height: 10),
                    _HeroHighlight(
                      icon: Icons.mark_email_read_rounded,
                      text: 'Gmail OTP protected registration',
                    ),
                    SizedBox(height: 10),
                    _HeroHighlight(
                      icon: Icons.shield_outlined,
                      text: 'Each store sees only its own data',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroHighlight extends StatelessWidget {
  const _HeroHighlight({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: opacity),
      ),
    );
  }
}

class _FadedMedIcon extends StatelessWidget {
  const _FadedMedIcon({
    required this.icon,
    required this.size,
    required this.angle,
  });

  final IconData icon;
  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Transform.rotate(
        angle: angle,
        child: Icon(
          icon,
          size: size,
          color: Colors.white.withValues(alpha: 0.10),
        ),
      ),
    );
  }
}
