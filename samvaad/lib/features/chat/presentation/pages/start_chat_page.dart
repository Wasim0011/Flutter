import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_routes.dart';
import '../../../auth/domain/entities/country_dial_code.dart';
import '../../../auth/presentation/controllers/onboarding_controller.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../auth/presentation/widgets/country_picker_sheet.dart';
import '../controllers/start_chat_controller.dart';

class StartChatPage extends ConsumerStatefulWidget {
  const StartChatPage({super.key});

  @override
  ConsumerState<StartChatPage> createState() => _StartChatPageState();
}

class _StartChatPageState extends ConsumerState<StartChatPage> {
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
      setState(() => _selectedCountry = chosen);
    }
  }

  String? _validatePhone(String? value) => _selectedCountry.validate(value);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final StartChatState state = ref.watch(startChatControllerProvider);
    final bool isSearching = state is StartChatSearching;
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;

    ref.listen<StartChatState>(startChatControllerProvider, (
      previous,
      next,
    ) async {
      if (next is StartChatReady) {
        final String? otherId = next.conversation.otherParticipantId(
          currentUserId ?? '',
        );
        String title = 'Chat';
        if (otherId != null) {
          final String? resolvedName = await ref.read(
            displayNameProvider(otherId).future,
          );
          title = (resolvedName != null && resolvedName.trim().isNotEmpty)
              ? resolvedName.trim()
              : otherId;
        }
        if (!context.mounted) return;
        context.pushReplacement(
          AppRoutes.conversation,
          extra: {'conversationId': next.conversation.id, 'title': title},
        );
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('New chat')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  enabled: !isSearching,
                  decoration: InputDecoration(
                    labelText: 'Phone number',
                    hintText: _selectedCountry.exampleNumber,
                    prefixIcon: CountryCodeButton(
                      selectedCountry: _selectedCountry,
                      enabled: !isSearching,
                      onTap: _pickCountry,
                    ),
                  ),
                  validator: _validatePhone,
                ),
                const SizedBox(height: 16),
                if (state is StartChatFailed)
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
                  onPressed: (isSearching || currentUserId == null)
                      ? null
                      : () {
                          if (!(_formKey.currentState?.validate() ?? false)) {
                            return;
                          }
                          ref
                              .read(startChatControllerProvider.notifier)
                              .startChatWithPhoneNumber(
                                currentUserId: currentUserId,
                                phoneNumber: _selectedCountry.toE164(
                                  _phoneController.text,
                                ),
                              );
                        },
                  child: isSearching
                      ? const SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        )
                      : const Text('Start chat'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
