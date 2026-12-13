import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_routes.dart';
import '../../../auth/domain/entities/country_dial_code.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/widgets/country_picker_sheet.dart';
import '../controllers/create_group_controller.dart';

class CreateGroupPage extends ConsumerStatefulWidget {
  const CreateGroupPage({super.key});

  @override
  ConsumerState<CreateGroupPage> createState() => _CreateGroupPageState();
}

class _CreateGroupPageState extends ConsumerState<CreateGroupPage> {
  final _titleController = TextEditingController();
  final _phoneController = TextEditingController();
  final List<String> _participantPhoneNumbers = <String>[];
  CountryDialCode _selectedCountry = CountryDialCode.india;

  @override
  void dispose() {
    _titleController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _pickCountry() async {
    final CountryDialCode? chosen = await showCountryPickerSheet(
      context: context,
      selectedCountry: _selectedCountry,
    );
    if (chosen != null && chosen != _selectedCountry && mounted) {
      setState(() => _selectedCountry = chosen);
    }
  }

  void _addParticipant() {
    final String? validationError = _selectedCountry.validate(
      _phoneController.text,
    );
    if (validationError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(validationError)));
      return;
    }
    final String e164 = _selectedCountry.toE164(_phoneController.text);
    if (_participantPhoneNumbers.contains(e164)) {
      _phoneController.clear();
      return;
    }
    setState(() {
      _participantPhoneNumbers.add(e164);
      _phoneController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final CreateGroupState state = ref.watch(createGroupControllerProvider);
    final bool isSubmitting = state is CreateGroupSubmitting;
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;

    ref.listen<CreateGroupState>(createGroupControllerProvider, (
      previous,
      next,
    ) {
      if (next is CreateGroupReady) {
        context.pushReplacement(
          AppRoutes.conversation,
          extra: {
            'conversationId': next.conversation.id,
            'title': next.conversation.title ?? 'Group',
          },
        );
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('New group')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(labelText: 'Group name'),
              ),
              const SizedBox(height: 16),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Add by phone number',
                        hintText: _selectedCountry.exampleNumber,
                        prefixIcon: CountryCodeButton(
                          selectedCountry: _selectedCountry,
                          enabled: !isSubmitting,
                          onTap: _pickCountry,
                        ),
                      ),
                      onSubmitted: (_) => _addParticipant(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline),
                    tooltip: 'Add participant',
                    onPressed: _addParticipant,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _participantPhoneNumbers
                    .map(
                      (phone) => Chip(
                        label: Text(phone),
                        onDeleted: () => setState(
                          () => _participantPhoneNumbers.remove(phone),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 24),
              if (state is CreateGroupFailed)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      state.message,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ElevatedButton(
                onPressed: (isSubmitting || currentUserId == null)
                    ? null
                    : () {
                        ref
                            .read(createGroupControllerProvider.notifier)
                            .create(
                              currentUserId: currentUserId,
                              participantPhoneNumbers: _participantPhoneNumbers,
                              title: _titleController.text,
                            );
                      },
                child: isSubmitting
                    ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Text('Create group'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
