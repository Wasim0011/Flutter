import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/router/app_routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/services/call_tone_player.dart';
import '../../domain/entities/call.dart';
import '../providers/call_providers.dart';
import '../providers/incoming_call_providers.dart';
import 'package:flutter/services.dart';

class IncomingCallPage extends ConsumerStatefulWidget {
  const IncomingCallPage({required this.call, super.key});

  final Call call;

  @override
  ConsumerState<IncomingCallPage> createState() => _IncomingCallPageState();
}

class _IncomingCallPageState extends ConsumerState<IncomingCallPage> {
  final CallTonePlayer _tonePlayer = CallTonePlayer();
  bool _requesting = false;
  bool _closing = false;
  static const MethodChannel _callScreenChannel = MethodChannel(
    'com.samvaad.samvaad/call_screen',
  );

  @override
  void initState() {
    super.initState();
    unawaited(
      _callScreenChannel
          .invokeMethod<void>('setCallWakeEnabled', {'enabled': true})
          .catchError((_) {}),
    );
  }

  void _closeScreen() {
    if (_closing || !mounted) return;
    _closing = true;
    unawaited(_tonePlayer.stop());
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/');
    }
  }

  Future<void> _accept(String userId, Call liveCall) async {
    if (_requesting || _closing) return;
    setState(() => _requesting = true);

    final List<Permission> needed = liveCall.isVideo
        ? [Permission.camera, Permission.microphone]
        : [Permission.microphone];
    final statuses = await needed.request();
    final bool granted = statuses.values.every((s) => s.isGranted);

    if (!mounted) return;
    setState(() => _requesting = false);

    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            liveCall.isVideo
                ? 'Camera and microphone access are required to join.'
                : 'Microphone access is required to join.',
          ),
        ),
      );
      return;
    }

    _closing = true;
    await _tonePlayer.stop();
    if (!mounted) return;
    context.pushReplacement(AppRoutes.call, extra: liveCall);
  }

  Future<void> _decline(String userId) async {
    if (_closing) return;
    await _tonePlayer.stop();
    await ref
        .read(callRepositoryProvider)
        .decline(callId: widget.call.id, userId: userId);
    _closeScreen();
  }

  @override
  void dispose() {
    unawaited(
      _callScreenChannel
          .invokeMethod<void>('setCallWakeEnabled', {'enabled': false})
          .catchError((_) {}),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String? userId = ref.watch(authStateChangesProvider).value?.id;
    final Call liveCall =
        ref.watch(watchCallProvider(widget.call.id)).value ?? widget.call;
    final CallPeerProfile? caller = ref
        .watch(callPeerProfileProvider(widget.call.callerId))
        .value;

    ref.listen<AsyncValue<Call?>>(watchCallProvider(widget.call.id), (_, next) {
      final Call? updated = next.value;
      if (updated != null &&
          updated.status != CallStatus.ringing &&
          !_closing) {
        _closeScreen();
      }
    });

    final String label = liveCall.isGroup
        ? (liveCall.isVideo
              ? 'Incoming group video call'
              : 'Incoming group voice call')
        : (liveCall.isVideo ? 'Incoming video call' : 'Incoming voice call');

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          child: Column(
            children: [
              const Spacer(),
              CircleAvatar(
                radius: 56,
                backgroundColor: theme.colorScheme.primaryContainer,
                backgroundImage: caller?.photoUrl != null
                    ? NetworkImage(caller!.photoUrl!)
                    : null,
                child: caller?.photoUrl == null
                    ? Icon(
                        Icons.person,
                        size: 56,
                        color: theme.colorScheme.onPrimaryContainer,
                      )
                    : null,
              ),
              const SizedBox(height: 24),
              Text(
                caller?.displayName ?? 'Calling…',
                style: theme.textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    liveCall.isVideo ? Icons.videocam : Icons.call,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const Spacer(flex: 2),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _CallActionButton(
                    icon: Icons.call_end,
                    color: theme.colorScheme.error,
                    label: 'Decline',
                    onPressed: userId == null ? null : () => _decline(userId),
                  ),
                  _CallActionButton(
                    icon: liveCall.isVideo ? Icons.videocam : Icons.call,
                    color: Colors.green.shade600,
                    label: 'Accept',
                    onPressed: (userId == null || _requesting)
                        ? null
                        : () => _accept(userId, liveCall),
                    loading: _requesting,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  const _CallActionButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Semantics(
          button: true,
          label: label,
          child: FloatingActionButton.large(
            heroTag: label,
            backgroundColor: color,
            onPressed: onPressed,
            child: loading
                ? const SizedBox(
                    height: 24,
                    width: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                : Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 10),
        Text(label),
      ],
    );
  }
}
