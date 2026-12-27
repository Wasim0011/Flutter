import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../domain/entities/call.dart';
import 'call_providers.dart';

part 'incoming_call_providers.g.dart';

class CallPeerProfile {
  const CallPeerProfile({required this.displayName, this.photoUrl});

  final String displayName;
  final String? photoUrl;
}

/// Most recent non-stale call ringing for [userId].
@riverpod
Stream<Call?> nextIncomingCall(Ref ref, String userId) {
  return ref
      .watch(callRepositoryProvider)
      .watchIncomingAndActiveCalls(userId)
      .map((calls) {
        final DateTime now = DateTime.now();
        final List<Call> ringingForMe =
            calls
                .where(
                  (c) =>
                      c.status == CallStatus.ringing &&
                      c.callerId != userId &&
                      now.difference(c.createdAt).inSeconds < 45,
                )
                .toList()
              ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return ringingForMe.isEmpty ? null : ringingForMe.first;
      });
}

@riverpod
Stream<Call?> watchCall(Ref ref, String callId) {
  return ref.watch(callRepositoryProvider).watchCall(callId);
}

@riverpod
Future<CallPeerProfile> callPeerProfile(Ref ref, String userId) async {
  final doc = await FirebaseFirestore.instance
      .collection('users')
      .doc(userId)
      .get();
  final data = doc.data();
  final String rawName = (data?['displayName'] as String?)?.trim() ?? '';
  final String? photoUrl = (data?['photoUrl'] as String?)?.trim();
  return CallPeerProfile(
    displayName: rawName.isEmpty ? 'Samvaad user' : rawName,
    photoUrl: (photoUrl == null || photoUrl.isEmpty) ? null : photoUrl,
  );
}
