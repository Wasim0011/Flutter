import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../../../core/router/app_routes.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../safety/data/safety_service.dart';
import '../../domain/entities/call.dart';
import '../providers/call_providers.dart';
import '../providers/incoming_call_providers.dart';

final callHistoryProvider = StreamProvider.family<List<Call>, String>((
  ref,
  userId,
) {
  return FirebaseFirestore.instance
      .collection('calls')
      .where('participantIds', arrayContains: userId)
      .orderBy('createdAt', descending: true)
      .limit(50)
      .snapshots()
      .map((snap) {
        return snap.docs.map((doc) {
          final Map<String, dynamic> data = doc.data();
          final String statusName = (data['status'] as String?) ?? 'ended';
          final CallStatus status = CallStatus.values.firstWhere(
            (s) => s.name == statusName,
            orElse: () => CallStatus.ended,
          );
          final String callTypeName = (data['callType'] as String?) ?? 'video';
          final String convId = (data['conversationId'] as String?) ?? '';

          return Call(
            id: doc.id,
            roomName: (data['roomName'] as String?) ?? doc.id,
            callerId: (data['callerId'] as String?) ?? '',
            participantIds:
                (data['participantIds'] as List?)
                    ?.whereType<String>()
                    .toList() ??
                const <String>[],
            status: status,
            callType: callTypeName == 'voice' ? CallType.voice : CallType.video,
            createdAt:
                (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
            conversationId: convId.isEmpty ? null : convId,
            answeredAt: (data['answeredAt'] as Timestamp?)?.toDate(),
            endedAt: (data['endedAt'] as Timestamp?)?.toDate(),
            endedBy: data['endedBy'] as String?,
            durationSeconds: (data['durationSeconds'] as num?)?.toInt() ?? 0,
          );
        }).toList();
      });
});

class CallsTabPage extends ConsumerStatefulWidget {
  const CallsTabPage({super.key});

  @override
  ConsumerState<CallsTabPage> createState() => _CallsTabPageState();
}

class _CallsTabPageState extends ConsumerState<CallsTabPage> {
  bool _missedOnly = false;

  Future<void> _callBack(String currentUserId, Call previous) async {
    final List<String> calleeIds = previous.participantIds
        .where((id) => id != currentUserId)
        .toList();
    if (calleeIds.isEmpty) return;

    final Set<String> blocked =
        ref.read(blockedUserIdsProvider(currentUserId)).value ??
        const <String>{};
    if (!previous.isGroup && blocked.contains(calleeIds.first)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unblock this user to place a call.')),
      );
      return;
    }

    final List<Permission> needed = previous.isVideo
        ? <Permission>[Permission.camera, Permission.microphone]
        : <Permission>[Permission.microphone];
    final statuses = await needed.request();
    if (!mounted) return;
    if (!statuses.values.every((s) => s.isGranted)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            previous.isVideo
                ? 'Camera and microphone access are required to call.'
                : 'Microphone access is required to call.',
          ),
        ),
      );
      return;
    }

    final result = await ref
        .read(callRepositoryProvider)
        .startCall(
          callerId: currentUserId,
          calleeIds: calleeIds,
          conversationId: previous.conversationId,
          callType: previous.callType,
        );
    if (!mounted) return;

    result.fold(
      onSuccess: (call) => context.push(AppRoutes.call, extra: call),
      onFailure: (failure) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t start call: ${failure.message}')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final String? userId = ref.watch(authStateChangesProvider).value?.id;
    if (userId == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final AsyncValue<List<Call>> callsAsync = ref.watch(
      callHistoryProvider(userId),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Calls')),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Row(
              children: <Widget>[
                ChoiceChip(
                  label: const Text('All'),
                  selected: !_missedOnly,
                  onSelected: (_) => setState(() => _missedOnly = false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Missed'),
                  selected: _missedOnly,
                  onSelected: (_) => setState(() => _missedOnly = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: callsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Couldn\'t load call history: $err',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              data: (allCalls) {
                final List<Call> calls = _missedOnly
                    ? allCalls.where((c) {
                        final bool isIncoming = c.callerId != userId;
                        return isIncoming &&
                            (c.status == CallStatus.missed ||
                                c.status == CallStatus.cancelled);
                      }).toList()
                    : allCalls;

                if (calls.isEmpty) {
                  return Center(
                    child: Text(
                      _missedOnly ? 'No missed calls yet.' : 'No calls yet.',
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: calls.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final Call call = calls[index];
                    return _CallHistoryTile(
                      call: call,
                      currentUserId: userId,
                      onCallBack: () => _callBack(userId, call),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CallHistoryTile extends ConsumerWidget {
  const _CallHistoryTile({
    required this.call,
    required this.currentUserId,
    required this.onCallBack,
  });

  final Call call;
  final String currentUserId;
  final VoidCallback onCallBack;

  String _formatWhen(DateTime dt) {
    final DateTime local = dt.toLocal();
    final DateTime now = DateTime.now();
    final String hh = local.hour.toString().padLeft(2, '0');
    final String mm = local.minute.toString().padLeft(2, '0');
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '$hh:$mm';
    }
    return '${local.day}/${local.month}/${local.year} · $hh:$mm';
  }

  String _formatDuration(int seconds) {
    if (seconds < 60) return '$seconds sec';
    final int minutes = seconds ~/ 60;
    final int rem = seconds % 60;
    return rem > 0 ? '$minutes min $rem sec' : '$minutes min';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final bool isMine = call.callerId == currentUserId;
    final String? peerId = call.participantIds
        .where((id) => id != currentUserId)
        .firstOrNull;
    final CallPeerProfile? peer = peerId == null
        ? null
        : ref.watch(callPeerProfileProvider(peerId)).value;

    final bool isMissedOrDeclined =
        call.status == CallStatus.declined ||
        (!isMine &&
            (call.status == CallStatus.missed ||
                call.status == CallStatus.cancelled));

    final IconData dirIcon = isMissedOrDeclined
        ? (isMine ? Icons.call_missed_outgoing : Icons.call_missed)
        : (isMine ? Icons.call_made : Icons.call_received);
    final Color statusColor = isMissedOrDeclined
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;

    final String title = call.isGroup
        ? (call.isVideo ? 'Group video call' : 'Group voice call')
        : (peer?.displayName ?? 'Samvaad user');

    final String statusLabel = switch (call.status) {
      CallStatus.missed => isMine ? 'No answer' : 'Missed',
      CallStatus.declined => 'Declined',
      CallStatus.cancelled => isMine ? 'Cancelled' : 'Missed',
      CallStatus.ended => _formatDuration(call.durationSeconds ?? 0),
      CallStatus.ringing => 'Ringing…',
      CallStatus.active => 'Ongoing',
    };

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        backgroundImage: (!call.isGroup && peer?.photoUrl != null)
            ? NetworkImage(peer!.photoUrl!)
            : null,
        child: (call.isGroup || peer?.photoUrl == null)
            ? Icon(call.isGroup ? Icons.group : Icons.person)
            : null,
      ),
      title: Text(
        title,
        style: TextStyle(
          color: isMissedOrDeclined ? theme.colorScheme.error : null,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Row(
        children: <Widget>[
          Icon(dirIcon, size: 14, color: statusColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '$statusLabel · ${_formatWhen(call.createdAt)}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      trailing: IconButton(
        tooltip: call.isVideo ? 'Call back (video)' : 'Call back (voice)',
        icon: Icon(
          call.isVideo ? Icons.videocam_outlined : Icons.call_outlined,
          color: theme.colorScheme.primary,
        ),
        onPressed: onCallBack,
      ),
    );
  }
}
