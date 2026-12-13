import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../controllers/otp_verification_controller.dart';
import '../controllers/phone_entry_controller.dart';

/// Second step of Samvaad's sign-in flow: enter the 6-digit OTP sent to
/// [phoneNumber] with high-contrast digit boxes and an animated blinking
/// cursor visible in both light and dark modes.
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
  bool _hasValidationError = false;

  @override
  void initState() {
    super.initState();
    _verificationId = widget.verificationId;
    _otpController.addListener(_onOtpChanged);
    _otpFocusNode.addListener(_onOtpChanged);
  }

  void _onOtpChanged() {
    if (!mounted) return;
    setState(() {
      if (_hasValidationError && _otpController.text.length == 6) {
        _hasValidationError = false;
      }
    });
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
    final bool valid = _formKey.currentState?.validate() ?? false;
    setState(() => _hasValidationError = !valid);
    if (!valid) {
      _otpFocusNode.requestFocus();
      return;
    }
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
    final Color activeAccent = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;
    final OtpVerificationState state = ref.watch(
      otpVerificationControllerProvider,
    );
    final int secondsRemaining = ref.watch(resendCooldownControllerProvider);
    final bool isSubmitting = state is OtpVerificationSubmitting;
    final String? errorMessage = state is OtpVerificationFailed
        ? state.message
        : null;
    final String code = _otpController.text;
    final bool hasAnyError = _hasValidationError || errorMessage != null;

    ref.listen<OtpVerificationState>(otpVerificationControllerProvider, (
      previous,
      next,
    ) {
      if (next is OtpVerificationSucceeded) {
        context.go(AppRoutes.splash);
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify your number'),
        centerTitle: true,
      ),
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
                Semantics(
                  label:
                      '6-digit verification code, ${code.length} of 6 digits entered',
                  child: GestureDetector(
                    onTap: () => _otpFocusNode.requestFocus(),
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        // Hidden input handles keyboard focus, SMS autofill,
                        // paste, and backspace while visual boxes render digits
                        // and the high-contrast blinking cursor.
                        SizedBox(
                          height: 58,
                          child: Opacity(
                            opacity: 0.01,
                            child: TextFormField(
                              controller: _otpController,
                              focusNode: _otpFocusNode,
                              autofocus: true,
                              enabled: !isSubmitting,
                              showCursor: false,
                              enableInteractiveSelection: false,
                              keyboardType: TextInputType.number,
                              textInputAction: TextInputAction.done,
                              autofillHints: const <String>[
                                AutofillHints.oneTimeCode,
                              ],
                              inputFormatters: <TextInputFormatter>[
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(6),
                              ],
                              decoration: const InputDecoration(
                                border: InputBorder.none,
                                errorStyle: TextStyle(fontSize: 0, height: 0),
                              ),
                              validator: _validateOtp,
                              onFieldSubmitted: (_) => _submit(),
                            ),
                          ),
                        ),
                        IgnorePointer(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: List<Widget>.generate(6, (int index) {
                              final bool hasDigit = index < code.length;
                              final bool isFocusedSlot =
                                  _otpFocusNode.hasFocus &&
                                  !isSubmitting &&
                                  (index == code.length ||
                                      (code.length == 6 && index == 5));
                              final bool showBlinkingCursor =
                                  _otpFocusNode.hasFocus &&
                                  !isSubmitting &&
                                  index == code.length &&
                                  code.length < 6;

                              final Color borderColor = hasAnyError
                                  ? theme.colorScheme.error
                                  : (isFocusedSlot || hasDigit)
                                  ? activeAccent
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.24)
                                        : theme.colorScheme.outlineVariant);

                              final Color fillColor = isFocusedSlot
                                  ? activeAccent.withValues(
                                      alpha: isDark ? 0.16 : 0.08,
                                    )
                                  : hasDigit
                                  ? activeAccent.withValues(
                                      alpha: isDark ? 0.12 : 0.06,
                                    )
                                  : (isDark
                                        ? Colors.white.withValues(alpha: 0.06)
                                        : Colors.white);

                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 160),
                                width: 46,
                                height: 56,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: fillColor,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: borderColor,
                                    width: isFocusedSlot ? 2.4 : 1.5,
                                  ),
                                ),
                                child: hasDigit
                                    ? Text(
                                        code[index],
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                      )
                                    : showBlinkingCursor
                                    ? OtpCursorIndicator(color: activeAccent)
                                    : const SizedBox.shrink(),
                              );
                            }),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                if (errorMessage != null || _hasValidationError)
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
                        errorMessage ??
                            'Enter all 6 digits sent to your phone.',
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
                            ? activeAccent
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

/// Smoothly blinking vertical cursor bar rendered inside the active OTP box
/// so users always see where the next digit will appear in both light and
/// dark themes.
class OtpCursorIndicator extends StatefulWidget {
  const OtpCursorIndicator({required this.color, super.key});

  final Color color;

  @override
  State<OtpCursorIndicator> createState() => _OtpCursorIndicatorState();
}

class _OtpCursorIndicatorState extends State<OtpCursorIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.15, end: 1.0).animate(_controller),
      child: Container(
        width: 2.4,
        height: 24,
        decoration: BoxDecoration(
          color: widget.color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

class _OtpIllustrationPainter extends CustomPainter {
  const _OtpIllustrationPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final Color strokeColor = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.56),
        width: size.width * 0.86,
        height: size.height * 0.72,
      ),
      Paint()..color = strokeColor.withValues(alpha: isDark ? 0.14 : 0.10),
    );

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
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    final RRect lockBody = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.55, size.height * 0.56),
        width: 34,
        height: 28,
      ),
      const Radius.circular(7),
    );
    canvas.drawRRect(lockBody, Paint()..color = strokeColor);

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
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );

    canvas.drawCircle(
      Offset(size.width * 0.55, size.height * 0.55),
      3.2,
      Paint()..color = isDark ? const Color(0xFF10151A) : Colors.white,
    );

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
