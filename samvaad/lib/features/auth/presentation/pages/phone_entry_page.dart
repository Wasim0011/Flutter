import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../controllers/phone_entry_controller.dart';

/// Entry point of Samvaad's sign-in flow: collect a phone number and
/// request an OTP.
class PhoneEntryPage extends ConsumerStatefulWidget {
  const PhoneEntryPage({super.key});

  @override
  ConsumerState<PhoneEntryPage> createState() => _PhoneEntryPageState();
}

class _PhoneEntryPageState extends ConsumerState<PhoneEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  /// Normalizes either a 10-digit Indian mobile number (e.g. `9876543210`)
  /// or an explicit E.164 string (e.g. `+919876543210`) into E.164 format.
  String _normalizePhone(String raw) {
    final String cleaned = raw.replaceAll(RegExp(r'[\s\-()]'), '').trim();
    if (cleaned.startsWith('+')) return cleaned;
    if (RegExp(r'^\d{10}$').hasMatch(cleaned)) return '+91$cleaned';
    return cleaned;
  }

  String? _validatePhone(String? value) {
    final String raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return 'Enter your phone number';
    }
    final String normalized = _normalizePhone(raw);
    final RegExp e164 = RegExp(r'^\+[1-9]\d{7,14}$');
    if (!e164.hasMatch(normalized)) {
      return 'Enter a valid 10-digit number or country code (e.g. +919876543210)';
    }
    return null;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final String normalized = _normalizePhone(_phoneController.text);
    ref.read(phoneEntryControllerProvider.notifier).submit(normalized);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PhoneEntryState>(phoneEntryControllerProvider, (previous, next) {
      if (next is PhoneEntrySent) {
        context.push(
          AppRoutes.otpVerification,
          extra: {
            'verificationId': next.verificationId,
            'phoneNumber': next.phoneNumber,
          },
        );
        ref.read(phoneEntryControllerProvider.notifier).reset();
      }
    });

    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final PhoneEntryState state = ref.watch(phoneEntryControllerProvider);
    final bool isSubmitting = state is PhoneEntrySubmitting;
    final String? errorMessage = state is PhoneEntryFailed
        ? state.message
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Sign in'), centerTitle: true),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 12),
                Center(
                  child: SizedBox(
                    width: 210,
                    height: 170,
                    child: CustomPaint(
                      painter: _PhoneAuthIllustrationPainter(isDark: isDark),
                    ),
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Enter your phone number\nto continue',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                Text(
                  'We\'ll send a 6-digit verification code via SMS.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 28),
                Semantics(
                  label:
                  'Phone number, India plus nine one prefix shown, enter ten digit mobile number',
                  child: TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    autofillHints: const <String>[
                      AutofillHints.telephoneNumber,
                    ],
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[\d+\s\-]')),
                      LengthLimitingTextInputFormatter(16),
                    ],
                    enabled: !isSubmitting,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Enter phone number',
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : AppColors.primary.withValues(alpha: 0.04),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      prefixIcon: Padding(
                        padding: const EdgeInsets.only(left: 14, right: 10),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Text('🇮🇳', style: TextStyle(fontSize: 20)),
                            const SizedBox(width: 8),
                            Text(
                              '+91',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              height: 22,
                              width: 1.2,
                              color: theme.colorScheme.outlineVariant,
                            ),
                          ],
                        ),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outlineVariant,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(
                          color: AppColors.primary,
                          width: 2,
                        ),
                      ),
                    ),
                    validator: _validatePhone,
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ),
                const SizedBox(height: 20),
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
                  label: 'Send OTP',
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
                        : const Text('Send OTP'),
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

/// Clean vector illustration depicting accessible mobile sign-in in
/// Samvaad's teal and coral palette.
class _PhoneAuthIllustrationPainter extends CustomPainter {
  const _PhoneAuthIllustrationPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint backdropPaint = Paint()
      ..color = AppColors.primary.withValues(alpha: isDark ? 0.16 : 0.10);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.56),
        width: size.width * 0.88,
        height: size.height * 0.72,
      ),
      backdropPaint,
    );

    // Phone card body
    final RRect phoneRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width * 0.48, size.height * 0.50),
        width: 86,
        height: 138,
      ),
      const Radius.circular(18),
    );
    canvas.drawRRect(
      phoneRect,
      Paint()..color = isDark ? const Color(0xFF1E293B) : Colors.white,
    );
    canvas.drawRRect(
      phoneRect,
      Paint()
        ..color = AppColors.primary
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    // Avatar badge inside card
    canvas.drawCircle(
      Offset(size.width * 0.48, size.height * 0.32),
      18,
      Paint()..color = AppColors.primary.withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      Offset(size.width * 0.48, size.height * 0.30),
      6.5,
      Paint()..color = AppColors.primary,
    );

    // Input bars inside card
    final Paint barPaint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.25);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.48, size.height * 0.52),
          width: 56,
          height: 12,
        ),
        const Radius.circular(6),
      ),
      barPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width * 0.48, size.height * 0.64),
          width: 56,
          height: 12,
        ),
        const Radius.circular(6),
      ),
      barPaint,
    );

    // Floating coral verification chat bubble
    final RRect bubble = RRect.fromRectAndRadius(
      Rect.fromLTWH(size.width * 0.60, size.height * 0.16, 52, 34),
      const Radius.circular(12),
    );
    canvas.drawRRect(bubble, Paint()..color = AppColors.accent);

    final Paint dotPaint = Paint()..color = Colors.white;
    for (int i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(size.width * 0.60 + 16 + (i * 10), size.height * 0.16 + 17),
        2.5,
        dotPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PhoneAuthIllustrationPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}