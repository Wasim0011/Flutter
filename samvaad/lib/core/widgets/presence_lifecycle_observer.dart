import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../features/auth/presentation/providers/auth_providers.dart';
import '../presence/presence_providers.dart';
import '../presence/presence_repository.dart';

/// Publishes the signed-in user's online presence while the app is resumed
/// and marks them offline when backgrounded or signed out.
class PresenceLifecycleObserver extends ConsumerStatefulWidget {
  const PresenceLifecycleObserver({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<PresenceLifecycleObserver> createState() =>
      _PresenceLifecycleObserverState();
}

class _PresenceLifecycleObserverState
    extends ConsumerState<PresenceLifecycleObserver>
    with WidgetsBindingObserver {
  late final PresenceRepository _presenceRepository;
  Timer? _heartbeatTimer;
  String? _activeUserId;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    _presenceRepository = ref.read(presenceRepositoryProvider);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeatTimer?.cancel();
    final String? uid = _activeUserId;
    if (uid != null) {
      unawaited(
        _presenceRepository.setOnlineStatus(userId: uid, isOnline: false),
      );
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final bool nextForeground = state == AppLifecycleState.resumed;
    if (_isForeground == nextForeground) return;
    _isForeground = nextForeground;

    final String? uid = _activeUserId;
    if (uid == null) return;

    if (nextForeground) {
      _startOnlineHeartbeat(uid);
    } else {
      _stopHeartbeatAndMarkOffline(uid);
    }
  }

  void _startOnlineHeartbeat(String userId) {
    _heartbeatTimer?.cancel();
    unawaited(
      _presenceRepository.setOnlineStatus(userId: userId, isOnline: true),
    );
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isForeground && _activeUserId == userId) {
        unawaited(
          _presenceRepository.setOnlineStatus(userId: userId, isOnline: true),
        );
      }
    });
  }

  void _stopHeartbeatAndMarkOffline(String userId) {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    unawaited(
      _presenceRepository.setOnlineStatus(userId: userId, isOnline: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? currentUserId = ref.watch(authStateChangesProvider).value?.id;

    if (currentUserId != _activeUserId) {
      final String? previousUserId = _activeUserId;
      _activeUserId = currentUserId;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (previousUserId != null) {
          _stopHeartbeatAndMarkOffline(previousUserId);
        }
        if (currentUserId != null && _isForeground) {
          _startOnlineHeartbeat(currentUserId);
        }
      });
    }

    return widget.child;
  }
}
