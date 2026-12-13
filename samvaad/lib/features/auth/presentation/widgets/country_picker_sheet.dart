import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/country_dial_code.dart';

/// Interactive prefix button displaying the selected country flag,
/// dial code, and dropdown indicator.
class CountryCodeButton extends StatelessWidget {
  const CountryCodeButton({
    required this.selectedCountry,
    required this.onTap,
    this.enabled = true,
    super.key,
  });

  final CountryDialCode selectedCountry;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      button: true,
      enabled: enabled,
      label:
          'Selected country ${selectedCountry.name}, ${selectedCountry.dialCode}. '
          'Tap to change country code',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.only(
            left: 14,
            right: 10,
            top: 12,
            bottom: 12,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(selectedCountry.flag, style: const TextStyle(fontSize: 20)),
              const SizedBox(width: 6),
              Text(
                selectedCountry.dialCode,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Container(
                height: 22,
                width: 1.2,
                color: theme.colorScheme.outlineVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens a searchable modal sheet allowing the user to select any country
/// and its international dialing code.
Future<CountryDialCode?> showCountryPickerSheet({
  required BuildContext context,
  required CountryDialCode selectedCountry,
}) {
  return showModalBottomSheet<CountryDialCode>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) =>
        _CountryPickerSheetContent(selectedCountry: selectedCountry),
  );
}

class _CountryPickerSheetContent extends StatefulWidget {
  const _CountryPickerSheetContent({required this.selectedCountry});

  final CountryDialCode selectedCountry;

  @override
  State<_CountryPickerSheetContent> createState() =>
      _CountryPickerSheetContentState();
}

class _CountryPickerSheetContentState
    extends State<_CountryPickerSheetContent> {
  final TextEditingController _searchController = TextEditingController();
  List<CountryDialCode> _filtered = CountryDialCode.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    setState(() {
      _filtered = CountryDialCode.search(query);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color activeColor = isDark
        ? const Color(0xFF4FD1C5)
        : AppColors.primary;

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.5,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: <Widget>[
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Select country',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              child: TextField(
                controller: _searchController,
                autofocus: true,
                onChanged: _onQueryChanged,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Search country or code (e.g. India, +44)',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () {
                            _searchController.clear();
                            _onQueryChanged('');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            const Divider(height: 1),
            Expanded(
              child: _filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'No countries match "${_searchController.text.trim()}"',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      itemCount: _filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final CountryDialCode country = _filtered[index];
                        final bool isSelected =
                            country == widget.selectedCountry;
                        return ListTile(
                          leading: Text(
                            country.flag,
                            style: const TextStyle(fontSize: 24),
                          ),
                          title: Text(
                            country.name,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                country.dialCode,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  color: isSelected
                                      ? activeColor
                                      : theme.colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (isSelected) ...<Widget>[
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.check_rounded,
                                  color: activeColor,
                                  size: 20,
                                ),
                              ],
                            ],
                          ),
                          onTap: () => Navigator.of(context).pop(country),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}
