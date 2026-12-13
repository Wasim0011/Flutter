import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/country_dial_code.dart';
import '../controllers/phone_entry_controller.dart';
import '../widgets/country_picker_sheet.dart';

/// Entry point of Samvaad's sign-in flow: collect an international phone
/// number with a searchable country selector and request an OTP.
class PhoneEntryPage extends ConsumerStatefulWidget {
  const PhoneEntryPage({super.key});

  @override
  ConsumerState<PhoneEntryPage> createState() => _PhoneEntryPageState();
}

class _PhoneEntryPageState extends ConsumerState<PhoneEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  CountryDialCode _selectedCountry = CountryDialCode.india;

  @override
  void dispose() {
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    final CountryDialCode? chosen = await showCountryPickerSheet(
      context: context,
      selectedCountry: _selectedCountry,
    );
    if (chosen != null && chosen != _selectedCountry && mounted) {
      setState(() {
        _selectedCountry = chosen;
      });
    }
  }

  String? _validatePhone(String? value) => _selectedCountry.validate(value);

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final String e164 = _selectedCountry.toE164(_phoneController.text);
    ref.read(phoneEntryControllerProvider.notifier).submit(e164);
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
    final Color brandAccent = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;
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
                      'Phone number for ${_selectedCountry.name} (${_selectedCountry.dialCode})',
                  child: TextFormField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.done,
                    autofillHints: const <String>[
                      AutofillHints.telephoneNumber,
                    ],
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[\d+\s\-()]')),
                      LengthLimitingTextInputFormatter(18),
                    ],
                    enabled: !isSubmitting,
                    cursorColor: brandAccent,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                    decoration: InputDecoration(
                      hintText: _selectedCountry.exampleNumber,
                      filled: true,
                      fillColor: isDark
                          ? Colors.white.withValues(alpha: 0.05)
                          : AppColors.primary.withValues(alpha: 0.04),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 18,
                      ),
                      prefixIcon: CountryCodeButton(
                        selectedCountry: _selectedCountry,
                        enabled: !isSubmitting,
                        onTap: _pickCountry,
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
                        borderSide: BorderSide(color: brandAccent, width: 2),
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

class _PhoneAuthIllustrationPainter extends CustomPainter {
  const _PhoneAuthIllustrationPainter({required this.isDark});

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final Color strokeColor = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;
    final Paint backdropPaint = Paint()
      ..color = strokeColor.withValues(alpha: isDark ? 0.14 : 0.10);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.5, size.height * 0.56),
        width: size.width * 0.88,
        height: size.height * 0.72,
      ),
      backdropPaint,
    );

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
        ..color = strokeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );

    canvas.drawCircle(
      Offset(size.width * 0.48, size.height * 0.32),
      18,
      Paint()..color = strokeColor.withValues(alpha: 0.18),
    );
    canvas.drawCircle(
      Offset(size.width * 0.48, size.height * 0.30),
      6.5,
      Paint()..color = strokeColor,
    );

    final Paint barPaint = Paint()..color = strokeColor.withValues(alpha: 0.25);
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
