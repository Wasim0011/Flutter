import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/router/app_routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../controllers/call_session_controller.dart';
import '../providers/incoming_call_providers.dart';

class IncomingCallGate extends ConsumerStatefulWidget {
  const IncomingCallGate({required this.child, super.key});

  final Widget child;

  static final Set<String> _handledCallIds = <String>{};
  static void markHandled(String callId) => _handledCallIds.add(callId);

  @override
  ConsumerState<IncomingCallGate> createState() => _IncomingCallGateState();
}

class _IncomingCallGateState extends ConsumerState<IncomingCallGate> {
  final Set<String> _handledCallIds = {};

  @override
  Widget build(BuildContext context) {
    final String? userId = ref.watch(authStateChangesProvider).value?.id;

    if (userId != null) {
      ref.listen(nextIncomingCallProvider(userId), (previous, next) {
        if (next.hasError) {
          debugPrint('IncomingCallGate stream error: ${next.error}');
          return;
        }
        final call = next.value;
        final bool busy =
            ref.read(callSessionControllerProvider) is! CallSessionIdle;
        if (call != null && !busy && !_handledCallIds.contains(call.id)) {
          _handledCallIds.add(call.id);
          ref.read(appRouterProvider).push(AppRoutes.incomingCall, extra: call);
        }
      });
    }

    return widget.child;
  }
}
