import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../controllers/otp_verification_controller.dart';
import '../controllers/phone_entry_controller.dart';

/// Second step of Samvaad's sign-in flow: enter the 6-digit OTP sent to
/// [phoneNumber] using individual rounded digit boxes.
class OtpVerificationPage extends ConsumerStatefulWidget {
  const OtpVerificationPage({
    required this.verificationId,
    required this.phoneNumber,
    super.key,
  });

  final String verificationId;
  final String phoneNumber;

  @override
  ConsumerState<OtpVerificationPage> createState() =>
      _OtpVerificationPageState();
}

class _OtpVerificationPageState extends ConsumerState<OtpVerificationPage> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();
  late String _verificationId;

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
    _otpController.addListener(_onOtpChanged);
    _otpFocusNode.addListener(_onOtpChanged);
  }

  void _onOtpChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _otpController.removeListener(_onOtpChanged);
    _otpFocusNode.removeListener(_onOtpChanged);
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  String? _validateOtp(String? value) {
    final String input = (value ?? '').trim();
    if (input.isEmpty) return 'Enter the 6-digit verification code';
    if (!RegExp(r'^\d{6}$').hasMatch(input)) {
      return 'Enter all 6 digits sent to your phone';
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    ref
        .read(otpVerificationControllerProvider.notifier)
        .submit(
      verificationId: _verificationId,
      otp: _otpController.text.trim(),
    );
  }

  Future<void> _resend() async {
    final phoneNotifier = ref.read(phoneEntryControllerProvider.notifier);
    await phoneNotifier.submit(widget.phoneNumber);

    final phoneState = ref.read(phoneEntryControllerProvider);
    if (phoneState is PhoneEntrySent) {
      setState(() => _verificationId = phoneState.verificationId);
      ref.read(resendCooldownControllerProvider.notifier).restart();
      phoneNotifier.reset();
    } else if (phoneState is PhoneEntryFailed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t resend: ${phoneState.message}')),
      );
      phoneNotifier.reset();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final OtpVerificationState state = ref.watch(
      otpVerificationControllerProvider,
    );
    final int secondsRemaining = ref.watch(resendCooldownControllerProvider);
    final bool isSubmitting = state is OtpVerificationSubmitting;
    final String? errorMessage = state is OtpVerificationFailed
        ? state.message
        : null;
    final String code = _otpController.text;

    ref.listen<OtpVerificationState>(otpVerificationControllerProvider, (
        previous,
        next,
        ) {
      if (next is OtpVerificationSucceeded) {
        context.go(AppRoutes.splash);
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Verify your number'), centerTitle: true),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 8),
                Center(
                  child: SizedBox(
                    width: 200,
                    height: 155,
                    child: CustomPaint(
                      painter: _OtpIllustrationPainter(isDark: isDark),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Enter the OTP sent to\nyour phone',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Sent to ${widget.phoneNumber}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                // Six individual rounded OTP boxes backed by a single focusable
                // TextFormField for seamless SMS autofill, backspace, and testing.
                GestureDetector(
                  onTap: () => _otpFocusNode.requestFocus(),
                  child: Stack(
                    alignment: Alignment.center,
                    children: <Widget>[
                      Opacity(
                        opacity: 0,
                        child: TextFormField(
                          controller: _otpController,
                          focusNode: _otpFocusNode,
                          autofocus: true,
                          enabled: !isSubmitting,
                          keyboardType: TextInputType.number,
                          textInputAction: TextInputAction.done,
                          autofillHints: const <String>[
                            AutofillHints.oneTimeCode,
                          ],
                          inputFormatters: <TextInputFormatter>[
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          validator: _validateOtp,
                          onFieldSubmitted: (_) => _submit(),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: List<Widget>.generate(6, (int index) {
                          final bool hasDigit = index < code.length;
                          final bool isActive =
                              _otpFocusNode.hasFocus &&
                                  (index == code.length ||
                                      (code.length == 6 && index == 5));
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 160),
                            width: 46,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: hasDigit
                                  ? AppColors.primary.withValues(
                                alpha: isDark ? 0.22 : 0.08,
                              )
                                  : (isDark
                                  ? Colors.white.withValues(alpha: 0.04)
                                  : Colors.white),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isActive || hasDigit
                                    ? AppColors.primary
                                    : theme.colorScheme.outlineVariant,
                                width: isActive ? 2.2 : 1.5,
                              ),
                            ),
                            child: Text(
                              hasDigit ? code[index] : '',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (errorMessage != null)
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer.withValues(
                          alpha: 0.45,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        errorMessage,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                Semantics(
                  button: true,
                  enabled: !isSubmitting,
                  label: 'Continue',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(54),
                      shape: const StadiumBorder(),
                      textStyle: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: isSubmitting ? null : _submit,
                    child: isSubmitting
                        ? const SizedBox(
                      height: 22,
                      width: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                        : const Text('Continue'),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Didn\'t receive any code?',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Semantics(
                  liveRegion: true,
                  child: TextButton(
                    onPressed: secondsRemaining == 0 && !isSubmitting
                        ? _resend
                        : null,
                    child: Text(
                      secondsRemaining == 0
                          ? 'Resend OTP'
                          : 'Resend OTP in ${secondsRemaining}s',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: secondsRemaining == 0
                            ? AppColors.primary
                            : theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Clean vector illustration depicting OTP verification lock & key in
/// Samvaad's teal and coral palette.
class _OtpIllustrationPainter extends CustomPainter {
  const _OtpIllustrationPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.56),
        width: size.width * 0.86,
        height: size.height * 0.72,
      ),
      Paint()
        ..color = AppColors.primary.withValues(alpha: isDark ? 0.16 : 0.10),
    );

    // Device outline
    final RRect device = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.55, size.height * 0.50),
        width: 78,
        height: 126,
      ),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      device,
      Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
    );
    canvas.drawRRect(
      device,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Padlock body
    final RRect lockBody = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.55, size.height * 0.56),
        width: 34,
        height: 28,
      ),
      const Radius.circular(7),
    );
    canvas.drawRRect(lockBody, Paint()..color = AppColors.primary);

    // Padlock shackle
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(size.width * 0.55, size.height * 0.44),
        width: 22,
        height: 22,
      ),
      3.14159,
      3.14159,
      false,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    // Keyhole
    canvas.drawCircle(
      Offset(size.width * 0.55, size.height * 0.55),
      3.2,
      Paint()..color = Colors.white,
    );

    // Coral verification key badge on the left
    canvas.drawCircle(
      Offset(size.width * 0.27, size.height * 0.52),
      13,
      Paint()..color = AppColors.accent,
    );
    canvas.drawCircle(
      Offset(size.width * 0.27, size.height * 0.52),
      5,
      Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.33, size.height * 0.50, 22, 5),
        const Radius.circular(2.5),
      ),
      Paint()..color = AppColors.accent,
    );
  }

  @override
  bool shouldRepaint(covariant _OtpIllustrationPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}