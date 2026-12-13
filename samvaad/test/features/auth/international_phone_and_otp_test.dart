import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:samvaad/features/auth/domain/entities/country_dial_code.dart';
import 'package:samvaad/features/auth/presentation/controllers/phone_entry_controller.dart';
import 'package:samvaad/features/auth/presentation/pages/otp_verification_page.dart';
import 'package:samvaad/features/auth/presentation/pages/phone_entry_page.dart';

class _FakePhoneEntryController extends PhoneEntryController {
  String? lastPhoneSubmitted;

  @override
  PhoneEntryState build() => const PhoneEntryIdle();

  @override
  Future<void> submit(String phoneNumber) async {
    lastPhoneSubmitted = phoneNumber;
  }
}

void main() {
  group('CountryDialCode', () {
    test(
      'defaults to India (+91) and normalizes local & international numbers',
      () {
        expect(CountryDialCode.india.dialCode, '+91');
        expect(CountryDialCode.india.toE164('9876543210'), '+919876543210');
        expect(CountryDialCode.india.toE164('098765 43210'), '+919876543210');
        expect(CountryDialCode.india.toE164('+447400123456'), '+447400123456');
      },
    );

    test('validates digit counts per selected country', () {
      expect(CountryDialCode.india.validate('9876543210'), isNull);
      expect(CountryDialCode.india.validate('12345'), isNotNull);

      final CountryDialCode sg = CountryDialCode.all.firstWhere(
        (c) => c.isoCode == 'SG',
      );
      expect(sg.validate('81234567'), isNull);
      expect(sg.validate('8123456789'), isNotNull);
    });

    test('searches by country name, ISO code, and dial code', () {
      expect(CountryDialCode.search('united kingdom').first.isoCode, 'GB');
      expect(CountryDialCode.search('+971').first.isoCode, 'AE');
      expect(CountryDialCode.search('jp').first.isoCode, 'JP');
    });
  });

  group('PhoneEntryPage international selector', () {
    testWidgets(
      'defaults to India (+91) and switches country via searchable picker',
      (tester) async {
        final fakeController = _FakePhoneEntryController();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              phoneEntryControllerProvider.overrideWith(() => fakeController),
            ],
            child: const MaterialApp(home: PhoneEntryPage()),
          ),
        );

        expect(find.text('🇮🇳'), findsOneWidget);
        expect(find.text('+91'), findsOneWidget);

        await tester.tap(find.text('+91'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).last, 'United Kingdom');
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ListTile, 'United Kingdom'));
        await tester.pumpAndSettle();

        expect(find.text('🇬🇧'), findsOneWidget);
        expect(find.text('+44'), findsOneWidget);

        await tester.enterText(find.byType(TextFormField), '7400123456');
        await tester.tap(find.text('Send OTP'));
        await tester.pump();

        expect(fakeController.lastPhoneSubmitted, '+447400123456');
      },
    );
  });

  group('OtpVerificationPage dark-mode cursor', () {
    testWidgets(
      'renders blinking cursor in active box in dark mode and advances as digits are entered',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: ThemeData.dark(),
              home: const OtpVerificationPage(
                verificationId: 'verif-1',
                phoneNumber: '+919876543210',
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byType(OtpCursorIndicator), findsOneWidget);

        await tester.enterText(find.byType(TextFormField), '123');
        await tester.pump();

        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.byType(OtpCursorIndicator), findsOneWidget);

        await tester.enterText(find.byType(TextFormField), '123456');
        await tester.pump();

        expect(find.byType(OtpCursorIndicator), findsNothing);
      },
    );
  });
}
