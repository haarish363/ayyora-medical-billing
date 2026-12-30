import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../data/app_repository.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import 'auth_widgets.dart';
import 'reset_password_screen.dart';

/// "Verify Email OTP" screen from the Ayyora mockup: 6 digit boxes, expiry
/// countdown, Verify & Save, Resend OTP and the target Gmail address.
class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.email,
    this.purpose = 'register',
    this.initialSeconds = 300,
    this.devCode,
    this.autoResend = false,
  });

  final String email;

  /// `register` verifies and logs in a new store; `reset` returns a reset
  /// token for the password reset screen.
  final String purpose;
  final int initialSeconds;
  final String? devCode;

  /// Used when login found an unverified store whose OTP has already expired.
  final bool autoResend;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  late final TextEditingController _codeController;
  late final FocusNode _focusNode;
  Timer? _timer;
  late int _secondsLeft;
  String? _devCode;
  String? _error;
  bool _verifying = false;
  bool _resending = false;
  bool _sendingInitial = false;

  bool get _isReset => widget.purpose == 'reset';

  @override
  void initState() {
    super.initState();
    _codeController = TextEditingController();
    _focusNode = FocusNode();
    _secondsLeft = widget.initialSeconds < 0 ? 0 : widget.initialSeconds;
    _devCode = widget.devCode;
    _startTimer();
    if (widget.autoResend) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _resend(silent: true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codeController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_secondsLeft <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _secondsLeft = _secondsLeft > 1 ? _secondsLeft - 1 : 0;
      });
      if (_secondsLeft <= 0) timer.cancel();
    });
  }

  void _applyChallenge(OtpChallenge challenge, {bool initial = false}) {
    setState(() {
      _secondsLeft = challenge.expiresInSeconds;
      _devCode = challenge.devCode ?? (initial ? null : _devCode);
      _error = null;
    });
    _startTimer();
  }

  Future<void> _resend({bool silent = false}) async {
    if (_resending || _verifying) return;
    setState(() {
      _resending = true;
      if (silent) _sendingInitial = true;
      _error = null;
    });
    try {
      final challenge = await context.read<AppState>().resendOtp(
            email: widget.email,
            purpose: widget.purpose,
          );
      if (!mounted) return;
      _applyChallenge(challenge, initial: silent);
      _codeController.clear();
      if (!silent) {
        _focusNode.requestFocus();
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            SnackBar(
              content: Text('A new OTP was sent to ${widget.email}'),
            ),
          );
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() {
          _resending = false;
          _sendingInitial = false;
        });
      }
    }
  }

  Future<void> _verify() async {
    FocusScope.of(context).unfocus();
    if (_verifying) return;
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP sent to your Gmail ID');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final state = context.read<AppState>();
      if (_isReset) {
        final resetToken = await state.verifyResetOtp(
          email: widget.email,
          code: code,
        );
        if (!mounted) return;
        setState(() => _verifying = false);
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => ResetPasswordScreen(
              email: widget.email,
              resetToken: resetToken,
            ),
          ),
        );
        return;
      }

      await state.verifyRegistration(email: widget.email, code: code);
      if (!mounted) return;
      // The store is verified and logged in; drop every auth route so the
      // dashboard (home) is visible.
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = e.message;
        if (e.code == 'OTP_EXPIRED' || e.code == 'OTP_LOCKED') {
          _secondsLeft = 0;
          _timer?.cancel();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = e.toString();
      });
    }
  }

  String get _timerLabel {
    if (_secondsLeft <= 0) {
      return 'OTP expired. Tap Resend OTP for a new code.';
    }
    final minutes = (_secondsLeft ~/ 60).toString().padLeft(2, '0');
    final seconds = (_secondsLeft % 60).toString().padLeft(2, '0');
    return 'OTP expires in $minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final expired = _secondsLeft <= 0;
    return AuthPageScaffold(
      title: 'Verify Email OTP',
      backKey: const ValueKey('otp-back'),
      onBack: () => Navigator.of(context).maybePop(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: EmailIllustration()),
          const SizedBox(height: 8),
          const AuthHeading(
            title: 'Verify Your Email',
            subtitle: 'Enter the 6-digit OTP sent to',
          ),
          const SizedBox(height: 4),
          Text(
            widget.email,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AuthColors.navy,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 22),
          _OtpBoxes(
            controller: _codeController,
            focusNode: _focusNode,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _verify(),
          ),
          const SizedBox(height: 16),
          if (_sendingInitial)
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Sending a new OTP to your Gmail...',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AuthColors.body,
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.schedule_rounded,
                  size: 17,
                  color: expired ? AuthColors.fieldError : AuthColors.bright,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _timerLabel,
                    key: const ValueKey('otp-timer'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: expired ? AuthColors.fieldError : AuthColors.navy,
                    ),
                  ),
                ),
              ],
            ),
          if (_devCode != null) ...[
            const SizedBox(height: 12),
            AuthInfoBanner(
              message: 'Local dev mode (OTP_DEV_MODE): your OTP is $_devCode',
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            AuthErrorBanner(message: _error!),
          ],
          const SizedBox(height: 20),
          GradientButton(
            key: const ValueKey('otp-verify'),
            label: _isReset ? 'Verify OTP' : 'Verify & Save',
            icon: Icons.check_circle_outline_rounded,
            loading: _verifying,
            onPressed: _verify,
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                "Didn't receive the OTP?",
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AuthColors.body,
                ),
              ),
              AuthLinkButton(
                key: const ValueKey('otp-resend'),
                label: _resending ? 'Sending...' : 'Resend OTP',
                fontSize: 13,
                onPressed: (_resending || _verifying) ? null : _resend,
              ),
            ],
          ),
          const SizedBox(height: 22),
          const AuthSecureFooter(),
        ],
      ),
    );
  }
}

/// Six rounded boxes driven by one hidden numeric field. Typing, pasting and
/// backspace all work naturally, and the active box follows the caret.
class _OtpBoxes extends StatelessWidget {
  const _OtpBoxes({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 372),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final boxWidth = math.min(
              58.0,
              (constraints.maxWidth - gap * 5) / 6,
            );
            return Stack(
              children: [
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, _) {
                    final code = value.text;
                    final activeIndex = code.length >= 6 ? 5 : code.length;
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 6; i++) ...[
                          if (i > 0) const SizedBox(width: gap),
                          _OtpBox(
                            key: ValueKey('otp-box-$i'),
                            width: boxWidth,
                            digit: i < code.length ? code[i] : '',
                            active: i == activeIndex,
                          ),
                        ],
                      ],
                    );
                  },
                ),
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.01,
                    child: TextField(
                      key: const ValueKey('otp-field'),
                      controller: controller,
                      focusNode: focusNode,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      showCursor: false,
                      enableInteractiveSelection: false,
                      style: const TextStyle(
                        color: Colors.transparent,
                        fontSize: 22,
                      ),
                      cursorColor: Colors.transparent,
                      decoration: const InputDecoration(
                        filled: false,
                        counterText: '',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OtpBox extends StatelessWidget {
  const _OtpBox({
    super.key,
    required this.width,
    required this.digit,
    required this.active,
  });

  final double width;
  final String digit;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: width,
      height: 58,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: active ? AuthColors.bright : AuthColors.border,
          width: active ? 1.8 : 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: active
                ? AuthColors.bright.withValues(alpha: 0.22)
                : const Color(0x100B4FA8),
            blurRadius: active ? 12 : 6,
            offset: Offset(0, active ? 4 : 2),
          ),
        ],
      ),
      child: Text(
        digit,
        maxLines: 1,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          color: AuthColors.navy,
          height: 1.1,
        ),
      ),
    );
  }
}
