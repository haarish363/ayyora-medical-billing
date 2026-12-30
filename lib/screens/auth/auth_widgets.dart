import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Blue palette used by the Ayyora login, registration and OTP screens.
class AuthColors {
  static const deep = Color(0xFF0A3F8F);
  static const blue = Color(0xFF0F5FC4);
  static const bright = Color(0xFF1E88E5);
  static const link = Color(0xFF1565C0);
  static const navy = Color(0xFF0B2550);
  static const body = Color(0xFF4B5F7A);
  static const muted = Color(0xFF7C93B3);
  static const border = Color(0xFFC6DAF3);
  static const icon = Color(0xFF5C7CA6);
  static const fieldError = Color(0xFFDC2626);
  static const star = Color(0xFFE04848);
  static const green = Color(0xFF1E9E5A);
  static const greenSoft = Color(0xFFE3F6EC);
  static const pageTop = Color(0xFFE9F3FF);
  static const pageBottom = Color(0xFFFDFEFF);

  static const headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A4AA6), Color(0xFF1565C0), Color(0xFF2389E8)],
  );

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B4AA3), Color(0xFF1565C0), Color(0xFF2B8CE6)],
  );

  static const buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF1F8BE8), Color(0xFF0C4DA3)],
  );
}

/// Soft blue page with the rounded card used on wide screens.
class AuthPageScaffold extends StatelessWidget {
  const AuthPageScaffold({
    super.key,
    required this.title,
    required this.onBack,
    required this.child,
    this.backKey,
  });

  final String title;
  final VoidCallback onBack;
  final Widget child;
  final Key? backKey;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthColors.pageTop,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 760;
          return Stack(
            children: [
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AuthColors.pageTop,
                        Color(0xFFF4F9FF),
                        AuthColors.pageBottom,
                      ],
                    ),
                  ),
                ),
              ),
              const Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _PageWavesPainter()),
                ),
              ),
              Column(
                children: [
                  AuthHeaderBar(title: title, onBack: onBack, backKey: backKey),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        wide ? 30 : 10,
                        16,
                        wide ? 34 : 30,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: wide ? 560 : 500),
                          child: wide ? AuthCard(child: child) : child,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// White rounded card wrapping the form on desktop / tablet widths.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(30, 30, 30, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0xFFD9E9FB)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A0B4FA8),
            blurRadius: 34,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Blue gradient header with a soft wave on its bottom edge.
class AuthHeaderBar extends StatelessWidget {
  const AuthHeaderBar({
    super.key,
    required this.title,
    required this.onBack,
    this.backKey,
  });

  final String title;
  final VoidCallback onBack;
  final Key? backKey;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: top + 90,
      child: Stack(
        children: [
          const Positioned.fill(
            child: ClipPath(
              clipper: _HeaderWaveClipper(),
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: AuthColors.headerGradient),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: top + 68,
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1040),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        IconButton(
                          key: backKey,
                          tooltip: 'Back',
                          onPressed: onBack,
                          icon: const Icon(Icons.arrow_back_rounded, size: 23),
                          style: IconButton.styleFrom(
                            foregroundColor: Colors.white,
                            minimumSize: const Size(44, 44),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.2,
                            ),
                          ),
                        ),
                        const SizedBox(width: 44),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderWaveClipper extends CustomClipper<Path> {
  const _HeaderWaveClipper();

  @override
  Path getClip(Size size) {
    final path = Path();
    path.lineTo(0, size.height - 20);
    path.quadraticBezierTo(
      size.width * 0.16,
      size.height - 38,
      size.width * 0.38,
      size.height - 22,
    );
    path.cubicTo(
      size.width * 0.58,
      size.height - 8,
      size.width * 0.82,
      size.height - 4,
      size.width,
      size.height - 22,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _PageWavesPainter extends CustomPainter {
  const _PageWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final back = Path()
      ..moveTo(0, h - 96)
      ..cubicTo(w * 0.22, h - 138, w * 0.42, h - 42, w * 0.68, h - 78)
      ..cubicTo(w * 0.84, h - 100, w * 0.94, h - 86, w, h - 68)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()..color = const Color(0xFFB9DCFF).withValues(alpha: 0.42),
    );
    final front = Path()
      ..moveTo(0, h - 44)
      ..cubicTo(w * 0.24, h - 84, w * 0.46, h - 8, w * 0.72, h - 40)
      ..cubicTo(w * 0.86, h - 58, w * 0.95, h - 46, w, h - 32)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()..color = const Color(0xFFD4E9FF).withValues(alpha: 0.62),
    );
  }

  @override
  bool shouldRepaint(covariant _PageWavesPainter oldDelegate) => false;
}

/// Rounded input used on the auth screens (white fill, blue border, red
/// required asterisk inside the floating label).
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.required = false,
    this.obscure = false,
    this.toggleKey,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction,
    this.autofillHints,
    this.validator,
    this.onFieldSubmitted,
    this.enabled = true,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final bool required;
  final bool obscure;
  final Key? toggleKey;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onFieldSubmitted;
  final bool enabled;
  final List<TextInputFormatter>? inputFormatters;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  late bool _obscure = widget.obscure;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AuthColors.border, width: 1.2),
    );
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: widget.obscure && _obscure,
      keyboardType: widget.keyboardType,
      textCapitalization: widget.textCapitalization,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      validator: widget.validator,
      onFieldSubmitted: widget.onFieldSubmitted,
      inputFormatters: widget.inputFormatters,
      autocorrect: !widget.obscure,
      enableSuggestions: !widget.obscure,
      style: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        color: AuthColors.navy,
      ),
      cursorColor: AuthColors.bright,
      decoration: InputDecoration(
        filled: true,
        fillColor: Colors.white,
        isDense: false,
        contentPadding: const EdgeInsets.fromLTRB(12, 18, 12, 18),
        label: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: widget.label),
              if (widget.required)
                const TextSpan(
                  text: ' *',
                  style: TextStyle(
                    color: AuthColors.star,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
        ),
        labelStyle: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: Color(0xFF3E5878),
        ),
        floatingLabelStyle: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: AuthColors.link,
        ),
        prefixIcon: Icon(widget.icon, size: 21, color: AuthColors.icon),
        prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 46),
        suffixIcon: widget.obscure
            ? IconButton(
                key: widget.toggleKey,
                tooltip: _obscure ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(
                  _obscure
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: AuthColors.icon,
                ),
              )
            : null,
        errorStyle: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: AuthColors.fieldError,
        ),
        errorMaxLines: 2,
        border: border,
        enabledBorder: border,
        disabledBorder: border,
        focusedBorder: border.copyWith(
          borderSide: const BorderSide(color: AuthColors.bright, width: 1.7),
        ),
        errorBorder: border.copyWith(
          borderSide: const BorderSide(color: AuthColors.fieldError, width: 1.4),
        ),
        focusedErrorBorder: border.copyWith(
          borderSide: const BorderSide(color: AuthColors.fieldError, width: 1.7),
        ),
      ),
    );
  }
}

/// Primary pill button with the Ayyora blue gradient.
class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.height = 54,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: (onPressed == null && !loading) ? 0.55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AuthColors.buttonGradient,
          borderRadius: BorderRadius.circular(height / 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x401565C0),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(height / 2),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            splashColor: Colors.white24,
            highlightColor: Colors.white10,
            child: SizedBox(
              height: height,
              child: Center(
                child: loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, color: Colors.white, size: 21),
                            const SizedBox(width: 10),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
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

/// White pill button with blue outline ("New User / Register").
class AuthOutlineButton extends StatelessWidget {
  const AuthOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AuthColors.link,
        backgroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: Color(0xFF2E7BD6), width: 1.4),
        shape: const StadiumBorder(),
        textStyle: const TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20),
            const SizedBox(width: 9),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

/// Inline red error box shown above the main action button.
class AuthErrorBanner extends StatelessWidget {
  const AuthErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF6C9C9)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.error_outline_rounded,
                size: 18, color: AuthColors.fieldError),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB91C1C),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Amber note shown when the server is running in local OTP dev mode.
class AuthInfoBanner extends StatelessWidget {
  const AuthInfoBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF5DDA6)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(Icons.science_outlined,
                size: 17, color: Color(0xFFB45309)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: Color(0xFF92400E),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Title + subtitle block centered above the auth forms.
class AuthHeading extends StatelessWidget {
  const AuthHeading({
    super.key,
    required this.title,
    required this.subtitle,
    this.compact = false,
  });

  final String title;
  final String subtitle;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: compact ? 20 : 22,
            fontWeight: FontWeight.w800,
            color: AuthColors.navy,
            letterSpacing: -0.4,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w500,
            color: AuthColors.body,
          ),
        ),
      ],
    );
  }
}

/// Small green lock badge used on the mail and store illustrations.
class AuthBadge extends StatelessWidget {
  const AuthBadge({super.key, required this.icon, this.size = 28});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AuthColors.green,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x331E9E5A),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Icon(icon, size: size * 0.56, color: Colors.white),
    );
  }
}

/// Round storefront illustration for the registration screen.
class StoreIllustration extends StatelessWidget {
  const StoreIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: const Color(0xFFE3F0FF),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFCDE3FB)),
            ),
          ),
          const Positioned(
            left: 0,
            top: 30,
            child: _Dot(size: 9, color: Color(0xFF9CC8F7)),
          ),
          const Positioned(
            right: 2,
            top: 22,
            child: _Dot(size: 7, color: Color(0xFFF7C66B)),
          ),
          const Positioned(
            right: 6,
            bottom: 12,
            child: _Dot(size: 8, color: Color(0xFF9ED9BC)),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x261565C0),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.storefront_rounded,
              size: 36,
              color: AuthColors.bright,
            ),
          ),
          const Positioned(
            right: 18,
            bottom: 10,
            child: AuthBadge(icon: Icons.add_rounded, size: 27),
          ),
        ],
      ),
    );
  }
}

/// Mail + lock illustration for the OTP verification screen.
class EmailIllustration extends StatelessWidget {
  const EmailIllustration({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 128,
      height: 110,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 108,
            height: 108,
            decoration: const BoxDecoration(
              color: Color(0xFFE5F1FF),
              shape: BoxShape.circle,
            ),
          ),
          const Positioned(
            left: 6,
            top: 22,
            child: _Dot(size: 8, color: Color(0xFF74B4F5)),
          ),
          const Positioned(
            left: 14,
            bottom: 24,
            child: _Dot(size: 6, color: Color(0xFFB7D9FB)),
          ),
          const Positioned(
            right: 6,
            top: 30,
            child: _Dot(size: 7, color: Color(0xFF74B4F5)),
          ),
          const Positioned(
            right: 12,
            bottom: 26,
            child: _Dot(size: 6, color: Color(0xFFB7D9FB)),
          ),
          // Envelope
          Container(
            width: 76,
            height: 58,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2E8BE6), Color(0xFF0F5FC4)],
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x331565C0),
                  blurRadius: 16,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            child: const Icon(
              Icons.mark_email_read_rounded,
              color: Colors.white,
              size: 34,
            ),
          ),
          const Positioned(
            right: 14,
            bottom: 8,
            child: AuthBadge(icon: Icons.lock_rounded, size: 30),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Green shield lock illustration used by the password reset screen.
class ShieldIllustration extends StatelessWidget {
  const ShieldIllustration({super.key, this.icon = Icons.lock_reset_rounded});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 108,
      height: 96,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 92,
            height: 92,
            decoration: BoxDecoration(
              color: const Color(0xFFE6F4FF),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFCFE4FB)),
            ),
          ),
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x261565C0),
                  blurRadius: 16,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Icon(icon, size: 32, color: AuthColors.bright),
          ),
          const Positioned(
            right: 14,
            bottom: 8,
            child: AuthBadge(icon: Icons.verified_user_rounded, size: 27),
          ),
        ],
      ),
    );
  }
}

/// Brand footer shown at the bottom of the OTP screen.
class AuthSecureFooter extends StatelessWidget {
  const AuthSecureFooter({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: const BoxDecoration(
            color: AuthColors.greenSoft,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.verified_user_rounded,
            size: 21,
            color: AuthColors.green,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Ayyora',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: AuthColors.blue,
            letterSpacing: -0.6,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 3),
        const Text(
          'Secure Registration',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: AuthColors.navy,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Your information is safe with us',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: AuthColors.body,
          ),
        ),
      ],
    );
  }
}

/// Helpers shared by the auth form validators.
String? validateEmailField(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return 'Enter your Gmail ID';
  final ok = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(text);
  return ok ? null : 'Enter a valid Gmail ID';
}

String? validatePhoneField(String? value) {
  final text = (value ?? '').trim();
  if (text.isEmpty) return 'Enter your phone number';
  final digits = text.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10 || digits.length > 15) {
    return 'Enter a valid phone number (10-15 digits)';
  }
  return null;
}

String? validateNewPassword(String? value) {
  final text = value ?? '';
  if (text.isEmpty) return 'Enter a password';
  if (text.length < 8) return 'Password must be at least 8 characters';
  return null;
}

/// Small text button styled with the auth link colour.
class AuthLinkButton extends StatelessWidget {
  const AuthLinkButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.fontSize = 13.5,
  });

  final String label;
  final VoidCallback? onPressed;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    // Keep the teal app-theme default out of the blue auth screens.
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: AuthColors.link,
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
        ),
      ),
      child: Text(label),
    );
  }
}
