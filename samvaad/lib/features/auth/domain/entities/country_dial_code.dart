/// Domain representation of a country's international dialing metadata
/// used for E.164 phone number formatting and validation.
class CountryDialCode {
  const CountryDialCode({
    required this.isoCode,
    required this.name,
    required this.dialCode,
    required this.flag,
    required this.minDigits,
    required this.maxDigits,
    required this.exampleNumber,
  });

  final String isoCode;
  final String name;
  final String dialCode;
  final String flag;
  final int minDigits;
  final int maxDigits;
  final String exampleNumber;

  /// Default country for Samvaad (`India +91`).
  static const CountryDialCode india = CountryDialCode(
    isoCode: 'IN',
    name: 'India',
    dialCode: '+91',
    flag: '🇮🇳',
    minDigits: 10,
    maxDigits: 10,
    exampleNumber: '98765 43210',
  );

  /// Curated list of international countries sorted alphabetically.
  static const List<CountryDialCode> all = <CountryDialCode>[
    CountryDialCode(
      isoCode: 'AF',
      name: 'Afghanistan',
      dialCode: '+93',
      flag: '🇦🇫',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '70 123 4567',
    ),
    CountryDialCode(
      isoCode: 'AU',
      name: 'Australia',
      dialCode: '+61',
      flag: '🇦🇺',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '412 345 678',
    ),
    CountryDialCode(
      isoCode: 'AT',
      name: 'Austria',
      dialCode: '+43',
      flag: '🇦🇹',
      minDigits: 10,
      maxDigits: 11,
      exampleNumber: '664 1234567',
    ),
    CountryDialCode(
      isoCode: 'BH',
      name: 'Bahrain',
      dialCode: '+973',
      flag: '🇧🇭',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '3600 1234',
    ),
    CountryDialCode(
      isoCode: 'BD',
      name: 'Bangladesh',
      dialCode: '+880',
      flag: '🇧🇩',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '1812 345678',
    ),
    CountryDialCode(
      isoCode: 'BE',
      name: 'Belgium',
      dialCode: '+32',
      flag: '🇧🇪',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '470 12 34 56',
    ),
    CountryDialCode(
      isoCode: 'BT',
      name: 'Bhutan',
      dialCode: '+975',
      flag: '🇧🇹',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '17 12 34 56',
    ),
    CountryDialCode(
      isoCode: 'BR',
      name: 'Brazil',
      dialCode: '+55',
      flag: '🇧🇷',
      minDigits: 10,
      maxDigits: 11,
      exampleNumber: '11 96123 4567',
    ),
    CountryDialCode(
      isoCode: 'CA',
      name: 'Canada',
      dialCode: '+1',
      flag: '🇨🇦',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '204 234 5678',
    ),
    CountryDialCode(
      isoCode: 'CN',
      name: 'China',
      dialCode: '+86',
      flag: '🇨🇳',
      minDigits: 11,
      maxDigits: 11,
      exampleNumber: '131 2345 6789',
    ),
    CountryDialCode(
      isoCode: 'DK',
      name: 'Denmark',
      dialCode: '+45',
      flag: '🇩🇰',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '32 12 34 56',
    ),
    CountryDialCode(
      isoCode: 'EG',
      name: 'Egypt',
      dialCode: '+20',
      flag: '🇪🇬',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '100 123 4567',
    ),
    CountryDialCode(
      isoCode: 'FI',
      name: 'Finland',
      dialCode: '+358',
      flag: '🇫🇮',
      minDigits: 9,
      maxDigits: 10,
      exampleNumber: '41 2345678',
    ),
    CountryDialCode(
      isoCode: 'FR',
      name: 'France',
      dialCode: '+33',
      flag: '🇫🇷',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '6 12 34 56 78',
    ),
    CountryDialCode(
      isoCode: 'DE',
      name: 'Germany',
      dialCode: '+49',
      flag: '🇩🇪',
      minDigits: 10,
      maxDigits: 11,
      exampleNumber: '1512 3456789',
    ),
    CountryDialCode(
      isoCode: 'HK',
      name: 'Hong Kong',
      dialCode: '+852',
      flag: '🇭🇰',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '5123 4567',
    ),
    india,
    CountryDialCode(
      isoCode: 'ID',
      name: 'Indonesia',
      dialCode: '+62',
      flag: '🇮🇩',
      minDigits: 9,
      maxDigits: 12,
      exampleNumber: '812 345 678',
    ),
    CountryDialCode(
      isoCode: 'IE',
      name: 'Ireland',
      dialCode: '+353',
      flag: '🇮🇪',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '85 012 3456',
    ),
    CountryDialCode(
      isoCode: 'IL',
      name: 'Israel',
      dialCode: '+972',
      flag: '🇮🇱',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '50 234 5678',
    ),
    CountryDialCode(
      isoCode: 'IT',
      name: 'Italy',
      dialCode: '+39',
      flag: '🇮🇹',
      minDigits: 9,
      maxDigits: 10,
      exampleNumber: '312 345 6789',
    ),
    CountryDialCode(
      isoCode: 'JP',
      name: 'Japan',
      dialCode: '+81',
      flag: '🇯🇵',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '90 1234 5678',
    ),
    CountryDialCode(
      isoCode: 'KE',
      name: 'Kenya',
      dialCode: '+254',
      flag: '🇰🇪',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '712 123456',
    ),
    CountryDialCode(
      isoCode: 'KW',
      name: 'Kuwait',
      dialCode: '+965',
      flag: '🇰🇼',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '500 12345',
    ),
    CountryDialCode(
      isoCode: 'MY',
      name: 'Malaysia',
      dialCode: '+60',
      flag: '🇲🇾',
      minDigits: 9,
      maxDigits: 10,
      exampleNumber: '12 345 6789',
    ),
    CountryDialCode(
      isoCode: 'MV',
      name: 'Maldives',
      dialCode: '+960',
      flag: '🇲🇻',
      minDigits: 7,
      maxDigits: 7,
      exampleNumber: '771 2345',
    ),
    CountryDialCode(
      isoCode: 'MX',
      name: 'Mexico',
      dialCode: '+52',
      flag: '🇲🇽',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '222 123 4567',
    ),
    CountryDialCode(
      isoCode: 'NP',
      name: 'Nepal',
      dialCode: '+977',
      flag: '🇳🇵',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '984 1234567',
    ),
    CountryDialCode(
      isoCode: 'NL',
      name: 'Netherlands',
      dialCode: '+31',
      flag: '🇳🇱',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '6 12345678',
    ),
    CountryDialCode(
      isoCode: 'NZ',
      name: 'New Zealand',
      dialCode: '+64',
      flag: '🇳🇿',
      minDigits: 8,
      maxDigits: 10,
      exampleNumber: '21 123 4567',
    ),
    CountryDialCode(
      isoCode: 'NG',
      name: 'Nigeria',
      dialCode: '+234',
      flag: '🇳🇬',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '802 123 4567',
    ),
    CountryDialCode(
      isoCode: 'NO',
      name: 'Norway',
      dialCode: '+47',
      flag: '🇳🇴',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '406 12 345',
    ),
    CountryDialCode(
      isoCode: 'OM',
      name: 'Oman',
      dialCode: '+968',
      flag: '🇴🇲',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '9212 3456',
    ),
    CountryDialCode(
      isoCode: 'PK',
      name: 'Pakistan',
      dialCode: '+92',
      flag: '🇵🇰',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '301 2345678',
    ),
    CountryDialCode(
      isoCode: 'PH',
      name: 'Philippines',
      dialCode: '+63',
      flag: '🇵🇭',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '905 123 4567',
    ),
    CountryDialCode(
      isoCode: 'PL',
      name: 'Poland',
      dialCode: '+48',
      flag: '🇵🇱',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '512 345 678',
    ),
    CountryDialCode(
      isoCode: 'PT',
      name: 'Portugal',
      dialCode: '+351',
      flag: '🇵🇹',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '912 345 678',
    ),
    CountryDialCode(
      isoCode: 'QA',
      name: 'Qatar',
      dialCode: '+974',
      flag: '🇶🇦',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '3312 3456',
    ),
    CountryDialCode(
      isoCode: 'RU',
      name: 'Russia',
      dialCode: '+7',
      flag: '🇷🇺',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '912 345 67 89',
    ),
    CountryDialCode(
      isoCode: 'SA',
      name: 'Saudi Arabia',
      dialCode: '+966',
      flag: '🇸🇦',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '51 234 5678',
    ),
    CountryDialCode(
      isoCode: 'SG',
      name: 'Singapore',
      dialCode: '+65',
      flag: '🇸🇬',
      minDigits: 8,
      maxDigits: 8,
      exampleNumber: '8123 4567',
    ),
    CountryDialCode(
      isoCode: 'ZA',
      name: 'South Africa',
      dialCode: '+27',
      flag: '🇿🇦',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '71 123 4567',
    ),
    CountryDialCode(
      isoCode: 'KR',
      name: 'South Korea',
      dialCode: '+82',
      flag: '🇰🇷',
      minDigits: 9,
      maxDigits: 10,
      exampleNumber: '10 2345 6789',
    ),
    CountryDialCode(
      isoCode: 'ES',
      name: 'Spain',
      dialCode: '+34',
      flag: '🇪🇸',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '612 34 56 78',
    ),
    CountryDialCode(
      isoCode: 'LK',
      name: 'Sri Lanka',
      dialCode: '+94',
      flag: '🇱🇰',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '71 234 5678',
    ),
    CountryDialCode(
      isoCode: 'SE',
      name: 'Sweden',
      dialCode: '+46',
      flag: '🇸🇪',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '70 123 45 67',
    ),
    CountryDialCode(
      isoCode: 'CH',
      name: 'Switzerland',
      dialCode: '+41',
      flag: '🇨🇭',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '78 123 45 67',
    ),
    CountryDialCode(
      isoCode: 'TH',
      name: 'Thailand',
      dialCode: '+66',
      flag: '🇹🇭',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '81 234 5678',
    ),
    CountryDialCode(
      isoCode: 'TR',
      name: 'Turkey',
      dialCode: '+90',
      flag: '🇹🇷',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '501 234 56 78',
    ),
    CountryDialCode(
      isoCode: 'AE',
      name: 'United Arab Emirates',
      dialCode: '+971',
      flag: '🇦🇪',
      minDigits: 9,
      maxDigits: 9,
      exampleNumber: '50 123 4567',
    ),
    CountryDialCode(
      isoCode: 'GB',
      name: 'United Kingdom',
      dialCode: '+44',
      flag: '🇬🇧',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '7400 123456',
    ),
    CountryDialCode(
      isoCode: 'US',
      name: 'United States',
      dialCode: '+1',
      flag: '🇺🇸',
      minDigits: 10,
      maxDigits: 10,
      exampleNumber: '202 555 0143',
    ),
    CountryDialCode(
      isoCode: 'VN',
      name: 'Vietnam',
      dialCode: '+84',
      flag: '🇻🇳',
      minDigits: 9,
      maxDigits: 10,
      exampleNumber: '91 234 56 78',
    ),
  ];

  /// Formats [rawInput] into an E.164 international phone string using this
  /// country's [dialCode] unless [rawInput] already starts with `+`.
  String toE164(String rawInput) {
    final String cleaned = rawInput.replaceAll(RegExp(r'[\s\-()]'), '').trim();
    if (cleaned.startsWith('+')) {
      return cleaned;
    }
    final String digitsOnly = cleaned.replaceAll(RegExp(r'\D'), '');
    final String national = digitsOnly.replaceFirst(RegExp(r'^0+'), '');
    return '$dialCode$national';
  }

  /// Validates [rawInput] against either full E.164 rules (when prefixed
  /// with `+`) or this country's subscriber digit bounds.
  String? validate(String? rawInput) {
    final String trimmed = (rawInput ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Enter your phone number';
    }

    final String cleaned = trimmed.replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.startsWith('+')) {
      if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(cleaned)) {
        return 'Enter a valid international phone number';
      }
      return null;
    }

    final String digitsOnly = cleaned.replaceAll(RegExp(r'\D'), '');
    final String national = digitsOnly.replaceFirst(RegExp(r'^0+'), '');

    if (national.length < minDigits || national.length > maxDigits) {
      if (minDigits == maxDigits) {
        return 'Enter a $minDigits-digit phone number for $name ($dialCode)';
      }
      return 'Enter $minDigits–$maxDigits digits for $name ($dialCode)';
    }

    final String e164 = '$dialCode$national';
    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(e164)) {
      return 'Enter a valid phone number for $name ($dialCode)';
    }
    return null;
  }

  /// Filters [all] by country name, ISO code, or dial code.
  static List<CountryDialCode> search(String query) {
    final String q = query.trim().toLowerCase();
    if (q.isEmpty) return all;
    final String normalizedQuery = q.startsWith('+') ? q.substring(1) : q;
    return all.where((country) {
      final String codeDigits = country.dialCode.substring(1);
      return country.name.toLowerCase().contains(q) ||
          country.isoCode.toLowerCase().contains(q) ||
          country.dialCode.contains(q) ||
          codeDigits.startsWith(normalizedQuery);
    }).toList();
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CountryDialCode &&
          other.isoCode == isoCode &&
          other.dialCode == dialCode);

  @override
  int get hashCode => Object.hash(isoCode, dialCode);
}
